{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = 4 %}
{% macro tap(y, x) %}
{% set tag = y ~ '_' ~ x %}
    BLT.S LR11 CR0 skip_{{ tag }} ;;
    BGE.S LR11 {{ cr.input_hw }}.L skip_{{ tag }} ;;
    SET LR12 CR0 ; SET LR10 LR8 ; SET LR13 LR11 ;;
{% if false %}
{% for bit in [64, 32, 16, 8, 4, 2, 1] %}
{% if bit < in0_d2 %}
    SET LR14 CR0 ;;
    INC LR14 {{ bit }} ;;
    BLT.S LR10 LR14 rem_{{ tag }}_{{ bit }} ;;
    DEC LR10 {{ bit }} ;;
{% for step in range(0, bit * in0_d3, 255) %}    INC LR13 {{ [255, bit * in0_d3 - step] | min }} ;;{% endfor %}
rem_{{ tag }}_{{ bit }}:
{% endif %}
{% endfor %}
{% else %}
divide_{{ tag }}:
    BLT.S LR10 {{ cr.pack }} remainder_{{ tag }} ;;
    DEC LR10 {{ pack }} ; INC LR12 {{ (4 * in0_d3 + 127) // 128 }} ; B divide_{{ tag }} ;;
remainder_{{ tag }}:
    BEQ LR10 CR0 lane_divide_{{ tag }} ;;
{% for step in range(0, in0_d3, 255) %}    INC LR13 {{ [255, in0_d3 - step] | min }} ;;{% endfor %}
    DEC LR10 1 ; B remainder_{{ tag }} ;;
{% endif %}
{% if kh == 1 and in0_d3 <= 128 %}    SET LR14 CR0 ;;{% endif %}
lane_divide_{{ tag }}:
    BLT.S LR13 LR15 lane_done_{{ tag }} ;;
    DEC LR13 128 ; INC LR12 1 ; B lane_divide_{{ tag }} ;;
lane_done_{{ tag }}:
    SET LR14 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
channel_loop_{{ tag }}:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR12 LR12 {{ cr.plane }} ; INC LR14 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR14 {{ cr.in0_d1 }} channel_loop_{{ tag }} ;;
    B end_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR5 LR5 {{ cr.in0_d1 }} ;;
    ADD LR5 LR5 {{ cr.in0_d1 }} ;;
end_{{ tag }}:
{% if x + 1 < kw %}    INC LR11 1 ;;{% endif %}
{% endmacro %}
{% macro tap_row(y) %}
    BLT.S LR8 CR0 skip_y_{{ y }} ;;
    BGE.S LR8 {{ cr.input_hw }}.H skip_y_{{ y }} ;;
    SET LR11 LR2 ;;
{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}
    B end_y_{{ y }} ;;
skip_y_{{ y }}:
    ADD LR5 LR5 {{ cr.skip_y }} ;;
end_y_{{ y }}:
{% if y + 1 < kh %}    INC LR8 1 ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if padding %}    DEC LR1 {{ padding }} ;;{% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
{% if not bias %}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 2 ; SET LR8 LR1 ;;
{% else %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR8 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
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
    BLT.S LR2 {{ cr.ends }}.L ox ;;
    INC LR1 {{ stride }} ;;
    BLT.S LR1 {{ cr.ends }}.H oy ;;
    HALT ;;
