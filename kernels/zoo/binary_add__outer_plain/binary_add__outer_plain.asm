{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.operand }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR1 CR0 ; INC LR2 128 ;;
loop:
{% for k in range(W) %}
    {{ add('CR15.L' if k < W - 1 else cr.tail ~ '.L') }}
{% endfor %}
    BLT.S LR4 {{ cr.limit }} loop ;;
    HALT ;;
