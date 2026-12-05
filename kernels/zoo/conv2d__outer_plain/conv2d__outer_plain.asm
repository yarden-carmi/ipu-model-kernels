{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% set pack = [1, 128 // out0_d1] | max %}

{% macro tap(p,y,x) %}
    BLT.S LR8 CR0 skip_{{p}}_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_{{p}}_{{y}}_{{x}} ;;
    BLT.S LR11 CR0 skip_{{p}}_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.L skip_{{p}}_{{y}}_{{x}} ;;
    SET LR12 LR9 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{([128, in0_d1 - c * 128] | min) - 1}} ; INC LR12 1 ;;
channel_{{p}}_{{y}}_{{x}}_{{c}}:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; SET LR13 LR10 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; INC LR10 1 ; BLT.S LR10 LR14 channel_{{p}}_{{y}}_{{x}}_{{c}} ;;
{% endfor %}
    B end_{{p}}_{{y}}_{{x}} ;;
skip_{{p}}_{{y}}_{{x}}:
    ADD LR5 LR5 {{cr.skip_tap}} ;;
end_{{p}}_{{y}}_{{x}}:
{% if x + 1 < kw %}    INC LR11 1 ; INC LR9 {{chunks}} ;;{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
{% if padding %}    DEC LR1 {{padding}} ; DEC LR6 {{padding * (in0_d3 + 1) * chunks}} ;;{% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
{% for p in range(pack) %}
    SET LR8 LR1 ; SET LR9 LR6 ;;
{% if p and out0_d3 % 2 %}
    SET LR7 CR0 ; INC LR7 1 ; SET LR11 LR2 ;;
    INC LR11 {{stride}} ;;
    BLT.S LR11 {{cr.ends}}.L same_row_second ;;
    INC LR8 {{stride}} ; INC LR9 {{stride * (in0_d3 - out0_d3 + 1) * chunks}} ;;
    BGE.S LR8 {{cr.ends}}.H no_second ;;
    B second_ready ;;
same_row_second:
    INC LR9 {{stride * chunks}} ;;
second_ready:
{% elif p %}    INC LR9 {{p * stride * chunks}} ;;{% endif %}
{% for y in range(kh) %}
    SET LR11 LR2 ;;
{% if p and out0_d3 % 2 %}
    INC LR11 {{stride}} ;;
    BLT.S LR11 {{cr.ends}}.L second_x_ok_{{y}} ;;
    SET LR11 CR0 ;;
{% if padding %}    DEC LR11 {{padding}} ;;{% endif %}
second_x_ok_{{y}}:
{% elif p %}    INC LR11 {{p * stride}} ;;{% endif %}
{% for x in range(kw) %}{{tap(p,y,x)}}{% endfor %}
{% if y + 1 < kh %}    INC LR8 1 ; INC LR9 {{(in0_d3 - kw + 1) * chunks}} ;;{% endif %}
{% endfor %}
{% if p and out0_d3 % 2 %}
    B second_done ;;
no_second:
    SET LR7 CR0 ;;
second_done:
{% endif %}
{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.blocks}} full_store ;;
{% if pack == 2 and out0_d3 % 2 %}
    BEQ LR7 CR0 partial_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
{% if pack == 2 and out0_d3 % 2 %}
partial_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.half}}.L {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
{% endif %}
full_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B block ;;
next_pixel:
{% if pack == 2 and out0_d3 % 2 %}
{% for step in range(2) %}
    INC LR2 {{stride}} ; INC LR6 {{stride * chunks}} ;;
    BLT.S LR2 {{cr.ends}}.L advance_done_{{step}} ;;
    SET LR2 CR0 ; INC LR1 {{stride}} ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
{% set delta = stride * (in0_d3 - out0_d3) * chunks %}
{% if delta > 0 %}    INC LR6 {{delta}} ;;{% elif delta < 0 %}    DEC LR6 {{-delta}} ;;{% endif %}
    BGE.S LR1 {{cr.ends}}.H all_done ;;
advance_done_{{step}}:
{% endfor %}
    B ox ;;
all_done:
    HALT ;;
{% else %}
    INC LR2 {{stride * pack}} ; INC LR6 {{stride * pack * chunks}} ;;
    BLT.S LR2 {{cr.ends}}.L ox ;;
{% set delta = stride * (in0_d3 - out0_d3) * chunks %}
{% if delta > 0 %}    INC LR6 {{delta}} ;;{% elif delta < 0 %}    DEC LR6 {{-delta}} ;;{% endif %}
    INC LR1 {{stride}} ;;
    BLT.S LR1 {{cr.ends}}.H oy ;;
    HALT ;;
{% endif %}
