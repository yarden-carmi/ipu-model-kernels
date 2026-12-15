{% macro add_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
{% if out0_d1 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * (out0_d1 // 128) * out0_d2 > 1 %}
fast_loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_loop ;;
{% endif %}
    {{ add_row('CR15.L') }}
    HALT ;;
{% else %}
group:
    SET LR2 CR0 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR2 1 ;;
{% if out0_d1 % 128 %}
    BEQ LR2 {{ cr.group_rows }} last ;;
{% endif %}
    {{ add_row('CR15.L') }}
    BLT.S LR2 {{ cr.group_rows }} loop ;;
    BEQ LR0 CR0 next ;;
{% if out0_d1 % 128 %}
last:
    {{ add_row(cr.tail ~ '.L') }}
{% endif %}
next:
    BLT.S LR1 {{ cr.rows }} group ;;
    HALT ;;
{% endif %}
