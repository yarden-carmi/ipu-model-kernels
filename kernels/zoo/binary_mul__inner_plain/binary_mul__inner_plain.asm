{% macro row(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
{% endmacro %}
{% macro fast_row(prefetch) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1 {% if prefetch %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% if out0_d2 % 128 == 0 or out0_d2 <= 128 %}
    {% set n = out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) %}
    {% if n <= 32 %}
        LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
        {% for i in range(n) %}{{ fast_row(not loop.last) }}{% endfor %}
    {% else %}
loop:
        {{ row(cr.tail) }}
        BLT.S LR1 {{ cr.total }} loop ;;
    {% endif %}
{% else %}
outer:
    SET LR5 CR0 ;;
    {% if (out0_d2 + 127) // 128 - 1 <= 32 %}
        {% for i in range((out0_d2 + 127) // 128 - 1) %}{{ row(cr.full) }}{% endfor %}
    {% else %}
inner:
        {{ row(cr.full) }}
        INC LR5 1 ; BLT.S LR5 {{ cr.full_limit }} inner ;;
    {% endif %}
    {{ row(cr.tail) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.outer }} outer ;;
{% endif %}
    HALT ;;
