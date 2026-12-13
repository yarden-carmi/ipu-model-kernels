{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
{% macro piped(mask, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if branch %}; BLT.S LR1 {{ cr.row_limit }} loop{% endif %} ;;
{% endmacro %}
{% if out0_d2 % 128 == 0 or out0_d2 <= 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row(cr.tail ~ '.L', true) }}
    {% endif %}
    {{ add_row(cr.tail ~ '.L', false) }}
{% elif (out0_d2 + 127) // 128 <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if out0_d0 * out0_d1 > 1 %}
loop:
    {% for i in range((out0_d2 + 127) // 128) %}
        {{ piped((cr.tail ~ '.L') if loop.last else 'CR15.L', loop.last) }}
    {% endfor %}
    {% endif %}
    {% for i in range((out0_d2 + 127) // 128 - 1) %}
        {{ piped('CR15.L') }}
    {% endfor %}
    {{ add_row(cr.tail ~ '.L', false) }}
{% else %}
    SET LR1 CR0 ; INC LR2 128 ; SET LR3 {{ cr.blocks }} ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; BEQ LR3 CR0 tail ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; B loop ;;
tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR3 {{ cr.blocks }} ; BLT.S LR4 {{ cr.penultimate }} loop ;;
{% endif %}
    HALT ;;
