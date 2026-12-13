{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR6 LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR1 1 ; INC LR4 1 ;;
{% endmacro %}
{% macro piped(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR6 LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR1 1 ; INC LR4 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro padding() %}
{% if ((out0_d2 + 127) // 128) % 2 %}
    SET LR6 LR4 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR4 1 ;;
{% endif %}
{% endmacro %}
{% if (out0_d2 + 127) // 128 <= 32 %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR3 LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if out0_d0 * out0_d1 > 1 %}
item_fast:
    {% for i in range((out0_d2 + 127) // 128) %}
    {{ piped((cr.tail ~ '.L') if loop.last else 'CR15.L', true) }}
    {% endfor %}
    {{ padding() }}
    DEC LR3 1 ;;
    BNE LR3 CR0 item_fast ;;
    {% endif %}
    {% for i in range((out0_d2 + 127) // 128) %}
    {{ piped((cr.tail ~ '.L') if loop.last else 'CR15.L', not loop.last) }}
    {% endfor %}
    {{ padding() }}
{% else %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR3 {{ cr.items }} ;;
item:
    SET LR2 {{ cr.full_blocks }} ;;
chunk:
    {{ add_row('CR15.L') }}
    DEC LR2 1 ;;
    BNE LR2 CR0 chunk ;;
    {{ add_row(cr.tail ~ '.L') }}
    {{ padding() }}
    DEC LR3 1 ;;
    BNE LR3 CR0 item ;;
{% endif %}
    HALT ;;
