{# Keep the first/middle/last 5/4/5 traversal. Each input pixel now
   occupies a whole channel vector, so replicate by row address, not scatter. #}
{% macro store(repeats) %}
    SET LR13 LR2 ; INC LR2 1 ;;
    {% for r in range(repeats) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    {% if not loop.last %}
    ADD LR13 LR13 {{ cr.out_stride }} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}

{% macro pixel(n, repeats) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ;;
    {% for x in range(n) %}
    {{ store(repeats) }}
    {% endfor %}
{% endmacro %}

{% macro input_y(tag, repeats) %}
    {% if in0_d3 == 1 %}
    {{ pixel(6, repeats) }}
    {% else %}
    {{ pixel(5, repeats) }}
    SET LR4 {{ cr.middle_x }} ;;
    BEQ LR4 CR0 last_x_{{ tag }} ;;
middle_x_{{ tag }}:
    {{ pixel(4, repeats) }}
    DEC LR4 1 ;;
    BLT.S CR0 LR4 middle_x_{{ tag }} ;;
last_x_{{ tag }}:
    {{ pixel(5, repeats) }}
    {% endif %}
    {% for r in range(repeats - 1) %}
    ADD LR2 LR2 {{ cr.out_stride }} ;;
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
plane:
    {% if in0_d2 == 1 %}
    {{ input_y('single', 6) }}
    {% else %}
    SET LR1 {{ cr.middle_y }} ;;
    {{ input_y('top', 5) }}
    BEQ LR1 CR0 bottom ;;
middle_y:
    {{ input_y('middle', 4) }}
    DEC LR1 1 ;;
    BLT.S CR0 LR1 middle_y ;;
bottom:
    {{ input_y('bottom', 5) }}
    {% endif %}
    BLT.S LR6 {{ cr.input_rows }} plane ;;
    HALT ;;
