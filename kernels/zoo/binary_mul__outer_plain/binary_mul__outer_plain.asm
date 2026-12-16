{% macro runblock(name, ds) %}
    SET LR1 LR2 ; SET LR4 LR2 ; SET LR3 CR0 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    SUB LR4 LR4 {{ cr.blocks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d0 * in0_d2 * in0_d3 > 1 %}
row_{{name}}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.blocks }} ; ADD LR4 LR4 {{ cr.blocks }} ; INC LR3 1 ; BLT.S LR3 {{ cr.lastloop }} row_{{name}} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR4 LR4 {{ cr.blocks }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if in0_d1 > 128 %}
block:
    {{ runblock('full', cr.full) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.lastblock }} block ;;
{% endif %}
    {{ runblock('tail', cr.tail) }}
    HALT ;;
