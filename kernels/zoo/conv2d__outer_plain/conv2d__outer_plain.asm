{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro tap(y, x) %}
    BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
{% if in0_d1 <= 128 and in0_d1 >= 3 %}
    SET LR12 LR9 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR13 1 ; INC LR14 {{in0_d1 - 3}} ; LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
fast_{{y}}_{{x}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; INC LR5 1 ; INC LR13 1 ; BLT.S LR13 LR14 fast_{{y}}_{{x}} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; INC LR13 1 ; B end_{{y}}_{{x}} ;;
{% else %}
    SET LR12 LR9 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR13 1 ; LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
channels_{{y}}_{{x}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; INC LR13 1 ; INC LR14 1 ;;
    BGE.S LR14 {{cr.in0_d1}} end_{{y}}_{{x}} ;;
    BLT.S LR13 LR15 load_{{y}}_{{x}} ;;
    SET LR13 CR0 ; INC LR12 1 ;;
    DEC LR13 1 ; LD.MULT R0 LR12 {{cr.in0}} ;;
load_{{y}}_{{x}}:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; B channels_{{y}}_{{x}} ;;
{% endif %}
skip_{{y}}_{{x}}:
    ADD LR5 LR5 {{cr.in0_d1}} ;;
end_{{y}}_{{x}}:
{% if x + 1 < kw %}
    INC LR11 1 ; ADD LR9 LR9 {{cr.plane}} ;;
{% endif %}
{% endmacro %}
{% macro tap_row(y) %}
    BLT.S LR8 CR0 skip_y_{{y}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_y_{{y}} ;;
    SET LR11 LR2 ;;
{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}
    B end_y_{{y}} ;;
skip_y_{{y}}:
    ADD LR5 LR5 {{cr.skip_y}} ;;
{% if kw > 1 %}
{% for x in range(kw-1) %}    ADD LR9 LR9 {{cr.plane}} ;; {% endfor %}
{% endif %}
end_y_{{y}}:
{% if y + 1 < kh %}
    INC LR8 1 ; ADD LR9 LR9 {{cr.steps}}.L ;;
{% endif %}
{% endmacro %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 127 ;;
{% if padding %}
    DEC LR1 {{padding}} ; DEC LR6 {{padding * (in0_d3 + 1) * ((in0_d1 + 127)//128)}} ;;
{% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; SET LR8 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ; SET LR9 LR6 ;;
{% for y in range(kh) %}{{tap_row(y)}}{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.blocks}} full_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B block ;;
next_pixel:
    INC LR2 {{stride}} ; INC LR6 {{stride * ((in0_d1 + 127)//128)}} ;;
    BLT.S LR2 {{cr.ends}}.L ox ;;
    INC LR1 {{stride}} ; ADD LR6 LR6 {{cr.steps}}.H ;;
    BLT.S LR1 {{cr.ends}}.H oy ;;
    HALT ;;
