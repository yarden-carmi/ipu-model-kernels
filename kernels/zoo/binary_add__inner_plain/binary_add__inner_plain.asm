{# Gather the two source rows into the packed destination row. #}
{% macro segment(slot) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR3 127 ; {% if slot == 0 %}DEC LR4 1{% else %}INC LR4 {{ slot * in0_d3 - 1 }}{% endif %} ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    SET LR6 CR0 ;;
    INC LR6 {{ slot * in0_d3 + in0_d3 - 1 }} ;;
segment{{ slot }}:
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.masks }}.L ; INC LR4 1 ; INC LR3 1 ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; AGG.SUM LR4 {{ cr.masks }}.L ; INC LR2 1 ; BLT.S LR4 LR6 segment{{ slot }} ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
loop:
    {{ segment(0) }}
    {{ segment(1) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR9 1 ; BLT.S LR9 {{ cr.penultimate_row }} next ;;
    HALT ;;
next:
    INC LR5 1 ; BLT.S CR0 CR1 loop ;;
    HALT ;;
