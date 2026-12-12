{% macro add_row(mask, prefetch, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 %}
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row('CR15.L', true, true) }}
{% endif %}
    {{ add_row('CR15.L', false) }}
{% else %}
    SET LR3 {{ cr.blocks }} ;;
loop:
    DEC LR3 1 ; BEQ LR3 CR0 tail ;;
    {{ add_row('CR15.L', true) }}
    B loop ;;
tail:
    {{ add_row(cr.tail ~ '.L', false) }}
    INC LR1 1 ; BLT.S LR1 {{ cr.rows }} next ;;
    HALT ;;
next:
    SET LR3 {{ cr.blocks }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; B loop ;;
{% endif %}
    HALT ;;
