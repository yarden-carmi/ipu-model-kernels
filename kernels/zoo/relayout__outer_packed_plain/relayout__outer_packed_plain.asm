{% if in0_d1 % 64 == 0 and (in0_d0 * 64) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ;;
loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.last }} loop ;;
    HALT ;;
{% else %}
{% macro group(label, lastrow, tail) %}
    SET LR4 CR0 ;;
{{ label }}_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; BEQ LR4 {{ lastrow }} {{ label }}_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR5 1 ; INC LR4 1 ; BEQ LR0 CR0 {{ label }}_row ;;
{{ label }}_tail:
    ACTIVATE.QUANTIZE identity {{ tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
outer:
    SET LR3 CR0 ;;
group:
    BEQ LR3 {{ cr.group_last }} final_group ;;
    {{ group('regular', cr.regular_last, cr.regular_tail) }}
    INC LR3 1 ; BEQ LR0 CR0 group ;;
final_group:
    {{ group('final', cr.final_last, cr.final_tail) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.outer_last }} outer ;;
    HALT ;;
{% endif %}
