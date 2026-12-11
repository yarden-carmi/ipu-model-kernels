{% macro add(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 or out0_d2 <= 128 %}
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add(cr.tail ~ '.L', true) }}
    BLT.S LR1 {{ cr.rows }} loop ;;
{% endif %}
    {{ add(cr.tail ~ '.L', false) }}
{% else %}
outer:
    SET LR3 {{ cr.blocks }} ;;
inner:
    DEC LR3 1 ; BEQ LR3 CR0 last ;;
    {{ add('CR15.L', true) }}
    B inner ;;
last:
    {{ add(cr.tail ~ '.L', true) }}
    BLT.S LR1 {{ cr.rows }} outer ;;
    {{ add('CR15.L', false) }}
{% endif %}
    HALT ;;
