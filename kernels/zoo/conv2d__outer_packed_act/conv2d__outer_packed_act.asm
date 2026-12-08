{% set pack = 128 // in0_d2 %}
{% set period = pack * (2 if stride == 2 and pack % 2 else 1) %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}

{# Each sparse weight row is already aligned with a packed input row.
   Reduce its products directly into the output pixel's channel lane. #}
{% macro dot_pair(input, last, tag) %}
    LD.MULT R0 {{ input }} CR0 ; SET LR11 LR9 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM LR11 {{ ds }} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0{% if input == 'LR6' %} ; ADD LR6 LR6 LR7{% endif %} ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM LR11 {{ ds }} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0{% if last %} ; ADD LR5 LR5 {{ cr.plane_rows }} ; INC LR9 1 ; BLT.S LR9 {{ cr.channels }} channel_{{ tag }}{% endif %} ;;
{% endmacro %}

{% macro pixel(tag, slot, advance) %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; SET LR5 LR4 ; SET LR9 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
{% if slot == 0 or slot == pack - 1 %}
    SET LR6 LR10 ; SET LR7 CR0 ;
    {{ 'BEQ LR3 CR0' if slot == 0 else 'BGE.S LR3 ' ~ cr.last_x }} channel_{{ tag }} ;;
    {{ 'SUB' if slot == 0 else 'ADD' }} LR6 LR4 CR1 ; SET LR7 {{ cr.plane_rows }} ;;
{% endif %}
channel_{{ tag }}:
    {{ dot_pair('LR5', slot != 0 and slot != pack - 1, tag) }}
{% if slot == 0 or slot == pack - 1 %}
    {{ dot_pair('LR6', true, tag) }}
{% endif %}
    INC LR15 1 ; INC LR3 {{ stride }}{% if advance %} ; INC LR4 {{ advance }}{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; BGE.S LR3 {{ cr.width }} next_y ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR13 CR1 ; SET LR15 CR0 ; INC LR14 128 ; LD.MULT.CYCLIC LR10 CR0 LR14 ;;
    DEC LR15 1 ; INC LR14 128 ;;
    INC LR14 128 ; LD.MULT.CYCLIC LR10 CR0 LR14 ;;
output_y:
    SET LR2 CR0 ; SET LR12 CR0 ; SET LR14 LR1 ;;
    INC LR2 2 ; BEQ LR1 CR0 top_y ;;
    INC.MODP2 LR14 CR0 4 ; BEQ LR1 {{ cr.last_y }} bottom_y ;;
    INC LR12 7 ;;
    BLT.S LR14 LR12 center_3 ;;
    INC LR12 7 ; ADD LR2 LR2 {{ cr.y_weights }} ;;
    BLT.S LR14 LR12 center_10 ;;
    ADD LR2 LR2 {{ cr.y_weights }} ; B center_ready ;;
center_10:
    DEC LR12 4 ; B center_ready ;;
center_3:
    DEC LR12 4 ;;
center_ready:
    SUB LR12 LR12 LR1 ; B row_ready ;;
bottom_y:
    ADD LR2 LR2 {{ cr.y_weights }} ;;
top_y:
{% for i in range(3) %}
    ADD LR2 LR2 {{ cr.y_weights }} ;;
{% endfor %}
row_ready:
    SET LR3 CR0 ; SET LR4 {{ cr.in0 }} ;;
x_group:
    SET LR8 LR2 ;;
{% for x in range(0, period, stride) %}
    {{ pixel(x, x % pack, (x + stride) // pack - x // pack) }}
{% endfor %}
    B x_group ;;
next_y:
    INC LR1 {{ stride }} ; BLT.S LR1 {{ cr.out_height }} output_y ;;
    HALT ;;
