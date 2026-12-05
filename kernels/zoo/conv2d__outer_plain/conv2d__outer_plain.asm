{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set cb = (in0_d1 + 127) // 128 %}
{% macro tap(y,x) %}
    BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
    BLT.S LR9 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR9 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
    SET LR11 LR14 ;;
{% for c in range(cb) %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; SET LR13 LR5 ;;
    LD.MULT R0 LR13 {{cr.weights}} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR4 {{ds}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR11 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR4 {{ds}} ; INC LR5 1 ;;
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    INC LR5 {{2 * cb}} ;;
end_{{y}}_{{x}}:
{% if x + 1 < kw %}    INC LR9 1 ; INC LR14 {{cb}} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
{% if padding %}    DEC LR6 {{padding * (in0_d3 + 1) * cb}} ;;{% endif %}
output_y:
    SET LR2 CR0 ; SET LR12 CR0 ;;
output_channel:
    LD.MULT.CYCLIC LR12 {{cr.weights}} LR0 ; SET LR4 CR0 ; SET LR7 LR6 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
    SET LR5 LR12 ;;
    INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
output_x:
    SET LR5 LR12 ; SET LR8 LR1 ; SET LR14 LR7 ;;
    INC LR5 2 ;;
{% if padding %}    DEC LR8 {{padding}} ;;{% endif %}
{% for y in range(kh) %}
    SET LR9 LR4 ;;
{% if stride == 2 %}    ADD LR9 LR9 LR4 ;;{% endif %}
{% if padding %}    DEC LR9 {{padding}} ;;{% endif %}
{{ tap(y,0) }}
{% for x in range(1,kw) %}{{ tap(y,x) }}{% endfor %}
{% if y + 1 < kh %}    INC LR8 1 ; INC LR14 {{(in0_d3 - kw + 1) * cb}} ;;{% endif %}
{% endfor %}
    INC LR4 1 ; INC LR7 {{stride * cb}} ; BLT.S LR4 {{cr.out_width}} output_x ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; ADD LR12 LR12 {{cr.weight_step}} ; INC LR2 1 ; BLT.S LR2 {{cr.out_channels}} output_channel ;;
    INC LR1 {{stride}} ; INC LR6 {{stride * in0_d3 * cb}} ; BLT.S LR1 {{cr.y_end}} output_y ;;
    HALT ;;
