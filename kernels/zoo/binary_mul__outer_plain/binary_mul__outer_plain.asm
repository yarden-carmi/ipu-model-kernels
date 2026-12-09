{% macro pixels(label, ds) %}
{{ label }}:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR4 LR4 {{ cr.blocks }} ; ADD LR2 LR2 {{ cr.blocks }} ; INC LR3 1 ; BLT.S LR3 {{ cr.last_pixel }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
block:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR2 LR1 ; SET LR3 CR0 ;;
    SUB LR4 LR1 {{ cr.blocks }} ; BEQ LR1 {{ cr.last_block }} finalblk ;;
    {{ pixels('pixel', cr.active) }}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_block }} block ;;
    HALT ;;
finalblk:
    SET LR3 CR0 ;;
    {{ pixels('finalpix', cr.tail) }}
    HALT ;;
