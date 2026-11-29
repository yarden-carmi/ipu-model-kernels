{% macro pixel(first, advance) %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 {{ cr.weight_fp32 if format == 'fp32' else cr.weight }} 0 LR14 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L {% if advance %}; INC LR8 1 {% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR1 ;;
x_loop:
    SET LR3 CR0 ;;
channel:
    SET LR6 CR0 ; SET LR7 LR5 ;;
y_loop:
    SET LR9 LR7 ;;
{% for y in range(4) %}
    SET LR8 LR9 ;;
{% for x in range(4) %}
    {{ pixel(y == 0 and x == 0, x != 3) }}
{% endfor %}
{% if y != 3 %}
    ADD LR9 LR9 {{ cr.w }} ;;
{% endif %}
{% endfor %}
    ADD LR7 LR7 {{ cr.vertical }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d2 }} y_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d1 }} channel ;;
    INC LR5 2 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} x_loop ;;
    ADD LR1 LR1 LR15 ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} batch ;;
    HALT ;;
