{% if out0_d2 % 128 == 0 or out0_d2 <= 128 %}
{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
    HALT ;;
{% else %}
{% macro add(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; INC LR2 128 ;;
outer:
    SET LR3 {{ cr.blocks }} ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; BEQ LR3 CR0 tail ;;
    {{ add('CR15.L') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BEQ LR0 CR0 loop ;;
tail:
    {{ add(cr.tail ~ '.L') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR4 {{ cr.penultimate }} outer ;;
    HALT ;;
{% endif %}
