{% macro step(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
loop:
{% if in0_d2 > 128 %}
    SET LR4 CR0 ;;
full:
    {{ step('CR15.L') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_chunks }} full ;;
{% endif %}
    {{ step(cr.masks ~ '.L') }}
    BLT.S LR1 LR14 loop ;;
    HALT ;;
