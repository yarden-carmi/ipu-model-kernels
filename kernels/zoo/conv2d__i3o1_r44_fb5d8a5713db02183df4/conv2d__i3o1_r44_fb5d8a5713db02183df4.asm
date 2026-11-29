{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set unroll = 8 %}
{% set lanes = ['LR9', 'LR12', 'LR14'] %}
{% macro channel(first, last, loop_label='') %}
{% if first %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR10 LR10 {{ cr.input_hw }}.H ;;
{% for t in range(2 * kw) %}
    MULT.RC.VE LR0 {{ lanes[t // 2] }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1
{% if t + 1 < 2 * kw %}
    ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% else %}
{% if not last %}    ; LD.MULT R0 LR10 {{ cr.in0 }} {% endif %}
{% if loop_label %}    ; INC LR11 {{ unroll }} ; BLT.S LR11 LR13 {{ loop_label }} {% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro tap_row(y) %}
    BLT.S LR8 CR0 skip_y_{{ y }} ;;
    BGE.S LR8 {{ cr.input_hw }}.H skip_y_{{ y }} ;;
    SET LR10 LR8 ; SET LR11 CR0 ;;
{% if in0_d1 > unroll %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
channels_{{ y }}:
{% for i in range(unroll) %}{{ channel(false, false, ('channels_' ~ y) if i + 1 == unroll else '') }}{% endfor %}
{% endif %}
{% set remaining = ((in0_d1 - 1) % unroll) + 1 %}
{% for i in range(remaining) %}{{ channel(i == 0 and in0_d1 <= unroll, i + 1 == remaining) }}{% endfor %}
    B end_y_{{ y }} ;;
skip_y_{{ y }}:
    ADD LR5 LR5 {{ cr.skip_y }} ;;
end_y_{{ y }}:
{% if y + 1 < kh %}    INC LR8 1 ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    LD.MULT R1 LR0 {{ cr.zero }} ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if in0_d1 > unroll * 2 %}
    INC LR13 {{ ((in0_d1 - 1) // unroll - 1) * unroll }} ;;
{% endif %}
{% if padding %}    DEC LR1 {{ padding }} ;;{% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
ox:
{# Redirect horizontally padded taps to an explicit zero in R1. #}
{% for x in range(kw) %}
    SET {{ lanes[x] }} LR2 ;;
{% if x %}    INC {{ lanes[x] }} {{ x }} ;;{% endif %}
    BLT.S {{ lanes[x] }} CR0 pad_x_{{ x }} ;;
    BLT.S {{ lanes[x] }} {{ cr.input_hw }}.L ready_x_{{ x }} ;;
pad_x_{{ x }}:
    SET {{ lanes[x] }} LR15 ;;
ready_x_{{ x }}:
{% endfor %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR8 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
{% for y in range(kh) %}{{ tap_row(y) }}{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B block ;;
next_pixel:
    INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.ends }}.L ox ;;
    INC LR1 {{ stride }} ;;
    BLT.S LR1 {{ cr.ends }}.H oy ;;
    HALT ;;
