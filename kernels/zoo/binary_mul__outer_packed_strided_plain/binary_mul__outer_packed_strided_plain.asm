{% macro product(ds=cr.ds_full) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% set span = 4 * out0_d2 %}
{% set rows = (span + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; DEC LR0 1 ;;
    {# The scalar is 1/sqrt(head width), synthesized in the input format. #}
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    ; INC LR4 1 ; BLT.S LR4 LR7 scale_loop ;;
    {% endif %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;

{% if out0_d3 % 4 == 0 and (rows == 1 or span % 128 == 0) %}
    {# Each complete head starts on an input pack boundary. Skip the unused
       trailing features at the end of each batch. #}
batch:
    SET LR2 LR1 ; ADD LR4 LR1 {{ cr.batch_last }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {% if out0_d1 * (out0_d3 // 4) * rows > 1 %}
row:
    {{ product(cr.ds_group) }} ; ACC.ADD.FIRST ; {{ store(cr.ds_group) }}
    ; INC LR2 1 ; INC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 LR4 row ;;
    {% endif %}
    {{ product(cr.ds_group) }} ; ACC.ADD.FIRST ; {{ store(cr.ds_group) }}
    ; INC LR3 1 ; ADD LR1 LR1 LR14 ;;
    BLT.S LR1 LR9 batch ;;
{% else %}
    {# Source packs continue across head boundaries; destination packs restart.
       Track the source row and lane independently of the destination row. #}
batch:
    SET LR2 LR1 ; SET LR11 CR0 ; SET LR6 {{ cr.four_and_pad }}.L ;;
    SET LR8 LR15 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
head:
    SET LR5 {{ cr.out0_d3 }} ;;
group:
    SET LR7 {{ cr.four_and_pad }}.L ; SET LR13 CR0 ;;
column:
    SET LR4 {{ cr.out0_d2 }} ;;
lane:
    {{ product() }} ; ACC.RESHAPE LRD10 LRD12 7 ;;
    ADDBI LRD10 1 ; ADDBI LRD12 1 ; DEC LR4 1 ;;
    BLT.S LR11 CR0 source_row ;;
dest_check:
    BLT.S LR13 CR0 dest_row ;;
column_check:
    BLT.S CR0 LR4 lane ;;
    DEC LR5 1 ; DEC LR6 1 ; DEC LR7 1 ;;
    BNE LR6 CR0 group_check ;;
    SET LR6 {{ cr.four_and_pad }}.L
    {% if span % 128 %}; INC LR2 1 ; SET LR11 CR0{% endif %} ;;
    {% if span % 128 %}
    BGE.S LR2 LR9 group_check ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {% endif %}
group_check:
    BEQ LR7 CR0 group_end ;;
    BNE LR5 CR0 column ;;
    {% if out0_d3 % 4 %}
    BEQ LR13 CR0 tail_padding ;;
    {{ store(cr.ds_tail) }} ; INC LR3 1 ;;
tail_padding:
    {% set tail_rows = (out0_d2 * (out0_d3 % 4) + 127) // 128 %}
    {% if tail_rows < rows %}
    SET LR7 CR0 ;;
zero_rows:
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; INC LR3 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.four_and_pad }}.H zero_rows ;;
    {% endif %}
    B head_end ;;
    {% endif %}
group_end:
    BEQ LR13 CR0 group_stored ;;
    {{ store(cr.ds_group) }} ; INC LR3 1 ;;
group_stored:
    BNE LR5 CR0 group ;;
head_end:
    DEC LR8 1 ;;
    BNE LR8 CR0 head ;;
    ADD LR1 LR1 LR14 ;;
    BLT.S LR1 LR9 batch ;;
    B finish ;;
source_row:
    INC LR2 1 ; SET LR11 CR0 ;;
    BGE.S LR2 LR9 dest_check ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; B dest_check ;;
dest_row:
    {{ store(cr.ds_full) }} ; INC LR3 1 ; SET LR13 CR0 ; B column_check ;;
{% endif %}
finish:
    HALT ;;
