{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% macro product(slot='LR0') -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }}
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% macro lut(table) %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    {# Seed's 1/sqrt(head width) coefficient, broadcast in R0. #}
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR4 1 ; BLT.S LR4 LR7 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; DEC LR3 1 ;;

{% set plane = out0_d2 * out0_d3 %}
{% set tail = plane % 128 %}
{% set full_rows = plane // 128 %}
{% if not tail %}
    {# All heads are row-aligned: stream the used prefix of each batch. #}
batch:
    SET LR2 LR1 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if full_rows * out0_d1 > 1 %}
rows:
    {{ product() }} ; ACC.ADD.FIRST ; {{ store(cr.ds_full) }}
    ; INC LR2 1 ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR4 LR5 rows ;;
    {% endif %}
    {{ product() }} ; ACC.ADD.FIRST ; {{ store(cr.ds_full) }} ; INC LR3 1 ; ADD LR1 LR1 {{ cr.batch_rows }} ;;
{% elif plane % 16 == 0 %}
    {# A head may start within a row. Rotate two adjacent source rows
       through the cyclic register and multiply the shifted window. #}
    SET LR7 CR0 ;;
    INC LR7 128 ;;
batch:
    SET LR2 LR1 ; SET LR9 CR0 ; SET LR8 {{ cr.out0_d1 }} ;;
head:
    SET LR10 CR0 ; SET LR11 LR9 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if full_rows %}
    BEQ LR9 CR0 aligned ;;
    INC.MODP2 LR10 LR7 9 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
    {% macro shifted_step() %}
    {{ product('LR11') }} ; ACC.ADD.FIRST ; {{ store(cr.ds_full) }} ; INC LR3 1 ; INC LR2 1
    ; INC.MODP2 LR10 LR7 9 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
    {% endmacro %}
    {% if full_rows <= 32 %}
    {% for i in range(full_rows - 1) %}
    {{ shifted_step() }}
    INC.MODP2 LR11 LR7 9 ;;
    {% endfor %}
    {% else %}
shifted:
    {{ shifted_step() }}
    INC.MODP2 LR11 LR7 9 ; INC LR4 1 ; BLT.S LR4 LR14 shifted ;;
    {% endif %}
    {{ product('LR11') }} ; ACC.ADD.FIRST ; {{ store(cr.ds_full) }} ; INC LR3 1 ;;
    INC.MODP2 LR11 LR7 9 ;;
    B tail_row ;;
aligned:
    {{ product() }} ; ACC.ADD.FIRST ; {{ store(cr.ds_full) }} ; INC LR2 1 ; INC LR3 1 ; INC LR4 1
    ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR4 LR6 aligned ;;
    {% endif %}
tail_row:
    ADD LR12 LR9 {{ cr.plane_tail }} ; BLE.S LR12 LR7 tail_store ;;
    INC LR2 1 ; INC.MODP2 LR10 LR7 9 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
tail_store:
    {{ product('LR11') }} ; ACC.ADD.FIRST ; {{ store(cr.ds_tail) }} ; INC LR3 1 ; INC.MODP2 LR9 {{ cr.plane_tail }} 7 ; DEC LR8 1 ;;
    BNE LR12 LR7 next_head ;;
    INC LR2 1 ;;
next_head:
    BNE LR8 CR0 head ;;
    ADD LR1 LR1 {{ cr.batch_rows }} ;;
{% else %}
    {# Arbitrary offsets that cannot start a hardware cyclic window. #}
batch:
    SET LR2 LR1 ; SET LR13 CR0 ; SET LR8 {{ cr.out0_d1 }} ;;
head:
    SET LR15 CR0 ; SET LR4 {{ cr.full_rows }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if full_rows %}
full_row:
    SET LR5 CR0 ; INC LR5 128 ;;
    {% endif %}
    {% macro gather(tag, ds) %}
{{ tag }}:
    {{ product() }} ; ACC.RESHAPE LRD12 LRD14 7 ; ADDBI LRD12 1 ; ADDBI LRD14 1 ; DEC LR5 1 ;;
    BLT.S LR13 CR0 {{ tag }}_wrap ;;
    BNE LR5 CR0 {{ tag }} ;;
    B {{ tag }}_store ;;
{{ tag }}_wrap:
    INC LR2 1 ; SET LR13 CR0 ; BEQ LR5 CR0 {{ tag }}_store ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B {{ tag }} ;;
{{ tag }}_store:
    {{ store(ds) }} ; INC LR3 1 ; SET LR15 CR0 ;;
    {% endmacro %}
    {% if full_rows %}
    {{ gather('full_gather', cr.ds_full) }}
    DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BNZ LR4 full_row ;;
    {% endif %}
    SET LR5 {{ cr.plane_tail }} ;;
    {{ gather('tail_gather', cr.ds_tail) }}
    DEC LR8 1 ;;
    BNE LR8 CR0 head ;;
    ADD LR1 LR1 {{ cr.batch_rows }} ;;
{% endif %}
    BLT.S LR1 {{ cr.batch_end }} batch ;;
    HALT ;;
