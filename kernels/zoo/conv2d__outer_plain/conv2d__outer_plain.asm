{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro tap(y, x) %}
    BLT.S LR11 CR0 skip_{{ y }}_{{ x }} ;;
    BGE.S LR11 {{ cr.input_hw }}.L skip_{{ y }}_{{ x }} ;;
    SET LR12 LR9 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR13 1 ;;
channels_{{ y }}_{{ x }}:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
channel_{{ y }}_{{ x }}:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR10 ;;
{% if cin <= 128 and kh > 1 %}
    MULT.RC.VE LR10 LR13 0 LR10 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; INC LR13 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR10 ;;
    MULT.RC.VE LR10 LR13 0 LR10 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; INC LR14 1 ;;
{% else %}
{% set unroll = 32 if cin % 32 == 0 else 16 %}
{% for i in range(unroll) %}
    MULT.RC.VE LR10 LR13 0 LR10 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; INC LR13 1 ; INC LR14 1 {% if i + 1 < unroll %}; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR10{% endif %} ;;
{% endfor %}
{% endif %}
    BGE.S LR14 {{ cr.in0_d1 }} end_{{ y }}_{{ x }} ;;
    BLT.S LR13 LR15 channel_{{ y }}_{{ x }} ;;
    SET LR13 CR0 ; INC LR12 1 ;;
    DEC LR13 1 ; B channels_{{ y }}_{{ x }} ;;
skip_{{ y }}_{{ x }}:
    ADD LR5 LR5 {{ cr.in0_d1 }} ;;
{% if cin <= 128 and kh > 1 %}    ADD LR5 LR5 {{ cr.in0_d1 }} ;; {% endif %}
end_{{ y }}_{{ x }}:
{% if x + 1 < kw %}
    INC LR11 1 ; ADD LR9 LR9 {{ cr.plane }}.L ;;
{% endif %}
{% endmacro %}
{% macro tap_row(y) %}
    BLT.S LR8 CR0 skip_y_{{ y }} ;;
    BGE.S LR8 {{ cr.input_hw }}.H skip_y_{{ y }} ;;
    SET LR11 LR2 ; SET LR9 LR6 ;;
{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}
    B end_y_{{ y }} ;;
skip_y_{{ y }}:
    ADD LR5 LR5 {{ cr.skip_y }} ;;
end_y_{{ y }}:
{% if y + 1 < kh %}
    INC LR8 1 ; ADD LR6 LR6 {{ cr.plane }}.H ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 127 ;;
{% if padding %} DEC LR1 {{ padding }} ; SUB LR0 LR0 {{ cr.plane }}.H ;; SUB LR0 LR0 {{ cr.plane }}.L ;; {% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %} DEC LR2 {{ padding }} ;; {% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR10 ;;
{% if cin <= 128 and kh > 1 %}
    MULT.RC.VE LR10 CR1 0 LR10 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR10 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; SET LR8 LR1 ; SET LR6 LR0 ;;
{% else %}
    MULT.RC.VE LR10 CR1 0 LR10 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; SET LR8 LR1 ; SET LR6 LR0 ;;
{% endif %}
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
{% for j in range(stride) %}    ADD LR0 LR0 {{ cr.plane }}.L ;;{% endfor %}
    BLT.S LR2 {{ cr.ends }}.L ox ;;
    INC LR1 {{ stride }} ;;
    ADD LR0 LR0 {{ cr.row_delta }} ;;
    BLT.S LR1 {{ cr.ends }}.H oy ;;
    HALT ;;
