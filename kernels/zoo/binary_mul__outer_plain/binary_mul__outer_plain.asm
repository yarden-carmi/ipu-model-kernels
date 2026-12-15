{% macro sweep(tag, ds) %}
    SET LR3 LR2 ; SET LR4 CR0 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
loop_{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR6 LR3 ; ADD LR3 LR3 {{ cr.blocks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.pixels }} loop_{{ tag }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
{% if (out0_d1 - 1) // 128 > 0 %}
block:
    {{ sweep('full', cr.full) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.lastblock }} block ;;
{% endif %}
    {{ sweep('tail', cr.tail) }}
    HALT ;;
