{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set packed = in0_d3 > 64 and cout <= 64 and cin <= 64 and cin % 2 == 0 %}

{% if packed %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro pair(tag, left=false, edge=0) %}
    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; SET LR12 LR0 ; SET LR14 LR1 ; SET LR8 LR0 ;;
    INC LR8 2 ; SET LR9 LR3 ; SET LR10 LR3 ;;
    DEC LR9 1 ; INC LR10 1 ; SET LR11 LR3 ;;
    INC LR11 2 ;;
py_{{ tag }}:
    BLT.S LR12 CR0 pskip_{{ tag }} ;;
    BGE.S LR12 {{ cr.plane }} pskip_{{ tag }} ;;
    SET LR6 LR14 ; SET LR7 {{ cr.channels }} ;;
pci_{{ tag }}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ;;
    {% for scalar in ['CR0' if left else 'LR9', 'LR3', 'CR0' if edge == 2 else 'LR10', 'CR0' if edge else 'LR11'] %}
    {% set last = loop.last %}
    {% for d in range(2) %}
    MULT.RC.VE LR15 {{ scalar }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD {% if not (last and d == 1) %}; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 {% else %}; ADD LR6 LR6 {{ cr.plane }} ; DEC LR7 1 ; BGT.S LR7 CR0 pci_{{ tag }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B pnext_{{ tag }} ;;
pskip_{{ tag }}:
    ADD LR5 LR5 {{ cr.tap_rows }} ;;
pnext_{{ tag }}:
    INC LR12 1 ; INC LR14 1 ; BLT.S LR12 LR8 py_{{ tag }} ;;
    {# Preserve both halves at higher precision by storing the rounding residual. #}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.pair_tmp }} LR15 ; SET LR7 LR2 ;;
    LD.MULT.CYCLIC LR15 {{ cr.pair_tmp }} LR15 ; INC LR7 64 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qo }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.pair_tmp }} LR13 ;;
    LD.MULT.CYCLIC LR13 {{ cr.pair_tmp }} LR7 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR7 CR1 0 LR15 {{ full }} {{ qo }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    {% if edge != 2 %}
    INC LR7 64 ;;
    MULT.RC.VE LR2 CR1 0 LR15 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR7 CR1 0 LR15 {{ full }} {{ qo }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    {% endif %}
    INC LR3 2 ;;
{% endmacro %}

    DEC LR0 1 ; DEC LR1 1 ; DEC LR4 1 ;;
    INC LR2 64 ; INC LR13 1 ; SET LR7 CR0 ;;
y_pair:
    SET LR3 CR0 ;;
    {{ pair('left', true) }}
x_pair:
    {{ pair('middle') }}
    BLT.S LR3 {{ cr.pair_end }} x_pair ;;
    {{ pair('right', false, 2 if in0_d3 % 2 else 1) }}
    INC LR0 1 ; INC LR1 1 ;;
    BLT.S LR0 {{ cr.last_y }} y_pair ;;
    HALT ;;
{% else %}

{% macro pixel(tag, left, right) %}
    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; SET LR12 LR0 ; INC LR5 1 ;;
    SET LR14 LR1 ;;
ky_{{ tag }}:
    BLT.S LR12 CR0 skip_{{ tag }} ;;
    BGE.S LR12 {{ cr.plane }} skip_{{ tag }} ;;
    SET LR9 LR3 ; SET LR6 LR14 ; SET LR7 {{ cr.channels }} ;;
    SET LR10 LR9 ; SET LR11 LR9 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    DEC LR10 1 ; INC LR11 1 ;;
ci_{{ tag }}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% for scalar in [ 'CR0' if left else 'LR10', 'LR9', 'CR0' if right else 'LR11' ] %}
    {% set last_tap = loop.last %}
    {% for digit in range(2) %}
    MULT.RC.VE LR15 {{ scalar }} 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 {% if last_tap and loop.last %}; ADD LR6 LR6 {{ cr.plane }} ; DEC LR7 1 ; BNE LR7 CR0 ci_{{ tag }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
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
{% endif %}
