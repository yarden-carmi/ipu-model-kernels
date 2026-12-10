{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set packed = in0_d3 > 64 and cout <= 64 and cin <= 64 and cin % 2 == 0 %}

{# Two horizontal taps share each coefficient row. The otherwise idle load
   slot fetches the next input channel into the other scalar register. #}
{% macro channel(left, right, reg, prefetch, count=false, again='') %}
    {% set l = 'CR0' if left else 'LR10' %}
    {% set r = 'CR0' if right else 'LR11' %}
    {% set adjust = 'INC' if reg == 0 else 'DEC' %}
    MULT.RC.VE LR15 {{ l }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD {% if prefetch %}; LD.MULT R{{ 1-reg }} LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.plane }}{% endif %} ;{% if count %} DEC LR7 2 ;{% endif %};
    MULT.RC.VE LR2 {{ r }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ;;
    MULT.RC.VE LR15 {{ l }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; {{ adjust }} LR10 128 ;;
    MULT.RC.VE LR2 {{ r }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ; {{ adjust }} LR11 128 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ; {{ adjust }} LR9 128 {% if again %}; BGT.S LR7 CR1 {{ again }}{% endif %} ;;
{% endmacro %}

{% macro pixel(tag, left, right) %}
    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; SET LR12 LR0 ; INC LR5 1 ;;
    SET LR14 LR1 ;;
ky_{{ tag }}:
    BLT.S LR12 CR0 skip_{{ tag }} ;;
    BGE.S LR12 {{ cr.height }} skip_{{ tag }} ;;
    SET LR9 LR3 ; SET LR6 LR14 ; SET LR7 {{ cr.channels }} ;;
    SET LR10 LR9 ; SET LR11 LR9 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    DEC LR10 1 ; INC LR11 1 ;;
    {% if packed %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% if cin > 2 %}
pair_{{ tag }}:
    {{ channel(left, right, 0, true, true) }}
    {{ channel(left, right, 1, true, false, 'pair_' ~ tag) }}
    {% endif %}
    {{ channel(left, right, 0, true) }}
    {{ channel(left, right, 1, false) }}
    {% else %}
ci_{{ tag }}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% for scalar in [ 'CR0' if left else 'LR10', 'LR9', 'CR0' if right else 'LR11' ] %}
    {% set last_tap = loop.last %}
    {% for digit in range(2) %}
    MULT.RC.VE LR15 {{ scalar }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 {% if last_tap and loop.last %}; ADD LR6 LR6 {{ cr.plane }} ; DEC LR7 1 ; BNE LR7 CR0 ci_{{ tag }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endif %}
    B advance_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR5 LR5 {{ cr.tap_rows }} ;;
advance_{{ tag }}:
    INC LR12 1 ; INC LR14 1 ; SET LR8 LR0 ;;
    INC LR8 3 ;;
    BLT.S LR12 LR8 ky_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR3 1 ;;
{% endmacro %}

    DEC LR0 1 ; DEC LR1 1 ; DEC LR4 1 ;;
    {% if packed %}INC LR2 64 ;;{% endif %}
y_loop:
    SET LR3 CR0 ;;
    {{ pixel('left', true, in0_d3 == 1) }}
    {% if in0_d3 > 2 %}
x_loop:
    {{ pixel('middle', false, false) }}
    BLT.S LR3 {{ cr.last_x }} x_loop ;;
    {% endif %}
    {% if in0_d3 > 1 %}
    {{ pixel('right', false, true) }}
    {% endif %}
    INC LR0 1 ; INC LR1 1 ;;
    BLT.S LR0 {{ cr.last_y }} y_loop ;;
    HALT ;;
