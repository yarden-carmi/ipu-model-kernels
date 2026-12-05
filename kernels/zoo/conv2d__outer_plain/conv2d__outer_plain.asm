{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set cb = (in0_d1 + 127) // 128 %}
{% macro tap(y,x) %}
    BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
    BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
    SET LR12 LR9 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    LD.MULT R0 LR12 {{cr.in0}} ;;
channel_{{y}}_{{x}}:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; INC LR14 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
    INC LR13 1 ;;
    BLT.S LR13 LR15 no_wrap_{{y}}_{{x}} ;;
    SET LR13 CR0 ; INC LR12 1 ;;
    BGE.S LR14 {{cr.in0_d1}} no_wrap_{{y}}_{{x}} ;;
    LD.MULT R0 LR12 {{cr.in0}} ;;
no_wrap_{{y}}_{{x}}:
    BLT.S LR14 {{cr.in0_d1}} channel_{{y}}_{{x}} ;;
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    ADD LR5 LR5 {{cr.skip_channel}} ;;
end_{{y}}_{{x}}:
{% if x + 1 < kw %}    INC LR11 1 ; INC LR9 {{cb}} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if padding %}    DEC LR1 {{padding}} ; DEC LR6 {{padding * (in0_d3 + 1) * cb}} ;;{% endif %}
oy:
    SET LR2 CR0 ; SET LR7 LR6 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; SET LR8 LR1 ; SET LR10 LR7 ;;
{% for y in range(kh) %}
    SET LR11 LR2 ; SET LR9 LR10 ;;
{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}
{% if y + 1 < kh %}    INC LR8 1 ; INC LR10 {{in0_d3 * cb}} ;;{% endif %}
{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.blocks}} full_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; B block ;;
next_pixel:
    INC LR2 {{stride}} ; INC LR7 {{stride * cb}} ;;
    BLT.S LR2 {{cr.ends}}.L ox ;;
    INC LR1 {{stride}} ; INC LR6 {{stride * in0_d3 * cb}} ;;
    BLT.S LR1 {{cr.ends}}.H oy ;;
    HALT ;;
