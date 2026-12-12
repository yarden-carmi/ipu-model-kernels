{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% macro store(ds, act=act_out0 | default('identity')) -%}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1
{%- endmacro %}
{% macro lut(table) %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}
{% macro count(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% if value <= 255 %}
    INC {{ reg }} {{ value }} ;;
    {% else %}
    INC {{ reg }} {{ value // 512 }} ;;
    {% for i in range(9) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% endfor %}
    INC {{ reg }} {{ value % 512 // 2 }} ;;
    INC {{ reg }} {{ value % 512 - value % 512 // 2 }} ;;
    {% endif %}
{% endmacro %}
{% macro gather() -%}
    MULT.RC.VE LR0 LR5 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR9 {{ cr.ds_full }}.H
    ; INC LR9 1
{%- endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    {# Seed's broadcast coefficient, derived from the head width. #}
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR8 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR8 1 ; BLT.S LR8 LR7 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ; DEC LR3 1 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    {{ count('LR7', out0_d0) }}

batch:
    SET LR1 LR4 ;;
    {{ count('LR6', out0_d1) }}
head:
    SET LR12 LR1 ; SET LR5 CR0 ; SET LR13 {{ cr.out0_d2 }} ;;
group:
    {{ count('LR11', group_rows) }}
    ADD LR11 LR11 LR3 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    INC LR10 9 ; DEC LR9 1 ;;
token:
    SET LR2 LR12 ; SET LR8 {{ cr.out0_d3 }} ;;
segment:
    {# Limit the prefetched run to the current output row and token. #}
    SUB LR15 LR14 LR9 ;;
    DEC LR15 1 ;;
    BLE.S LR15 LR8 segment_count ;;
    SET LR15 LR8 ;;
segment_count:
    SUB LR8 LR8 LR15 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    BEQ LR15 CR1 feature_last ; DEC LR15 1 ;;
feature:
    {{ gather() }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.chunks_padding }}.L
    ; DEC LR15 1 ; BGT.S LR15 CR1 feature ;;
feature_last:
    {{ gather() }} ; ADD LR2 LR2 {{ cr.chunks_padding }}.L ;;
    INC LR9 1 ;;
    BEQ LR9 LR14 row_full ; DEC LR9 1 ;;
    B token_done ;;
row_full:
    {{ store(full) }} ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    BNE LR8 CR0 segment ;;
token_done:
    INC LR5 1 ; DEC LR13 1 ; DEC LR10 1 ;;
    BNE LR5 LR14 token_in_chunk ;;
    SET LR5 CR0 ; INC LR12 1 ;;
token_in_chunk:
    BEQ LR13 CR0 final_group ;;
    BNE LR10 CR0 token ;;
    BLT.S LR9 CR0 pad_group ;;
    {{ store(cr.group_ds ~ '.L') }} ; B pad_group ;;
final_group:
    BLT.S LR9 CR0 pad_group ;;
    {{ store(cr.group_ds ~ '.H') }} ;;
pad_group:
    BEQ LR3 LR11 group_done ;;
pad_row:
    {{ store(cr.chunks_padding ~ '.H', 'identity') }} ;;
    BLT.S LR3 LR11 pad_row ;;
group_done:
    BNE LR13 CR0 group ;;
    ADD LR1 LR1 {{ cr.head_rows }} ; DEC LR6 1 ;;
    BNE LR6 CR0 head ;;
    ADD LR4 LR4 {{ cr.batch_rows }} ; DEC LR7 1 ;;
    BNE LR7 CR0 batch ;;
    HALT ;;
