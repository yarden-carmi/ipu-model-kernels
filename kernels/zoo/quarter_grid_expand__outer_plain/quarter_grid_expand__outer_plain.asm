{% macro pixel(n) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% for i in range(n) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    {% endfor %}
{% endmacro %}

{% macro output_row(tag) %}
    SET LR6 LR1 ;;
    {{ pixel(5) }}
    {% if w > 2 %}
    SET LR3 CR0 ;;
x_{{ tag }}:
    {{ pixel(4) }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.middle_x }} x_{{ tag }} ;;
    {% endif %}
    {{ pixel(5) }}
{% endmacro %}

{% macro rows(tag, count) %}
    SET LR4 CR0 ;;
repeat_{{ tag }}:
    {{ output_row(tag) }}
    INC LR4 1 ;;
    BLT.S LR4 {{ count }} repeat_{{ tag }} ;;
    ADD LR1 LR1 {{ cr.width }} ;;
{% endmacro %}

    SET LR1 CR0 ; SET LR2 CR0 ;;
    {{ rows('first', cr.five) }}
    {% if h > 2 %}
    SET LR5 CR0 ;;
y_middle:
    {{ rows('middle', cr.four) }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.middle_y }} y_middle ;;
    {% endif %}
    {{ rows('last', cr.five) }}
    HALT ;;
