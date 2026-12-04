{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set compact = 2 <= in0_d1 <= 64 and out0_d1 <= 64 %}
{% set paired = in0_d1 == 64 and out0_d1 == 64 and kh == 3 and kw == 3 %}
{% if paired %}
# The final channel also primes the next weight block. On the final tap
# this fetch lands in the zero-filled tail of the folded weight tensor.
{% macro dot(p, pass) %}
dot_{{p}}_{{pass}}:
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR13 {{ds}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR13 1 ; INC LR5 1 ; BLT.S LR13 LR4 dot_{{p}}_{{pass}} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR15 {{ds}} ; LD.MULT R0 LR5 {{cr.weights}} ; SET LR13 LR14 ; INC LR5 1 {% if p == 3 and pass == 0 %}; BEQ {{cr.qf_in0}}.L LR12 skip_residual{% elif p == 3 and pass == 1 %}; B end_residual{% endif %} ;;
{% endmacro %}
# Each padded pixel has two scratch rows: shifted, then unshifted. A
# cyclic window straddling the two slots preserves each pixel's scale.
{% macro pixel(t, prev, slot) %}
{% set wpad = in0_d3 + 2 %}
{% set offset = 2 * ((t//3 - prev//3) * wpad + t%3 - prev%3) + (1 if slot == 'LR10' else -1) %}
    {{'INC' if offset >= 0 else 'DEC'}} LR9 {{offset | abs}} ; LD.MULT.CYCLIC LR9 {{cr.partial}} {{slot}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR7 64 ; INC LR10 128 ; SET LR14 CR0 ;;
    DEC LR14 1 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR4 61 ; INC LR15 63 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
    SET LR9 LR14 ;;
clear_pad:
    ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.partial}} LR9 ; INC LR9 1 ; BLT.S LR9 LR12 clear_pad ;;
    SET LR9 LR14 ; SET LR6 LR14 ; SET LR12 CR0 ;;
    INC LR12 255 ; SET LR8 CR1 ; INC LR6 {{2 * (in0_d3 + 3)}} ;;
    INC LR12 41 ;;
copy_y:
    SET LR11 CR0 ;;
copy_x:
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR10 ; INC LR9 1 ; INC LR11 1 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.partial}} LR6 ; INC LR6 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.partial}} LR6 ; INC LR6 1 ; BLT.S LR11 {{cr.input_hw}}.L copy_x ;;
    INC LR6 4 ; INC LR8 1 ; BLT.S LR8 {{cr.input_hw}}.H copy_y ;;
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR3 LR14 ;;
{% if padding %}    SET LR11 {{cr.input_hw}}.H ;; DEC LR11 2 ;;{% endif %}
{% if padding %}    DEC LR1 {{padding}} ;;
{% else %}    INC LR6 {{2 * (in0_d3 + 3)}} ;;{% endif %}
paired_y:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
paired_x:
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ; SET LR5 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.weights}} ; SET LR9 LR6 ; SET LR13 LR14 ;;
{% for p in range(5) %}
{% if p == 0 %}    LD.MULT.CYCLIC LR9 {{cr.partial}} LR0 ;;
{% else %}{{ pixel(2*p, 2*p-1, 'LR0') }}{% endif %}
{{ pixel([2*p+1, 8] | min, 2*p, 'LR10') }}
{% if padding and p == 0 %}    BLT.S LR1 CR0 zero_pair_{{p}} ;;{% endif %}
{% if padding and p == 3 %}    BGE.S LR1 LR11 zero_pair_{{p}} ;;{% endif %}
{{ dot(p, 0) }}
{% if p < 4 %}{{ dot(p, 1) }}{% endif %}
{% if p == 3 %}
skip_residual:
    INC LR5 63 ;;
    LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
end_residual:
{% endif %}
{% if padding and p in [0, 3] %}
    B end_zero_pair_{{p}} ;;
zero_pair_{{p}}:
    INC LR5 127 ;;
    LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
end_zero_pair_{{p}}:
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR2 {{stride}} ; INC LR6 {{2*stride}} ;;
    BLT.S LR2 {{cr.ends}}.L paired_x ;;
{% set step = 2 * stride * (in0_d3 + 2 - out0_d3) %}
    INC LR1 {{stride}} ; {{'INC' if step >= 0 else 'DEC'}} LR6 {{step | abs}} ;;
    BLT.S LR1 {{cr.ends}}.H paired_y ;;
    HALT ;;
{% else %}
{% macro tap(y, x) %}
    BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
    BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
    SET LR12 LR9 ;;
{% for c in range((in0_d1 + 127)//128) %}
{% set lanes = [128, in0_d1 - c * 128] | min %}
{% if compact %}
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR13 CR0 ; SET LR15 {{cr.compact_end}} ;;
    DEC LR13 1 ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
compact_{{y}}_{{x}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR13 LR15 compact_{{y}}_{{x}} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ;;
{% else %}
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    DEC LR13 1 ; INC LR12 1 ;;
{% if lanes > 1 %}
    INC LR15 {{lanes - 2}} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
{% if lanes > 1 %}
channel_{{y}}_{{x}}_{{c}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; INC LR14 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR14 LR15 channel_{{y}}_{{x}}_{{c}} ;;
{% endif %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
{% endif %}
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
{% if compact %}
    INC LR5 {{in0_d1}} ;;
{% else %}
    ADD LR5 LR5 {{cr.skip_y}} ;;
{% endif %}
end_{{y}}_{{x}}:
{% if x + 1 < kw %}
    INC LR11 1 ; ADD LR9 LR9 {{cr.plane}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
{% if compact %}    INC LR10 64 ;;
{% endif %}
{% if padding %}    DEC LR1 {{padding}} ; DEC LR6 {{padding * (in0_d3 + 1) * ((in0_d1 + 127)//128)}} ;;{% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; SET LR8 LR1 ; SET LR9 LR6 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
{% for y in range(kh) %}
    SET LR11 LR2 ;;
{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}
{% if y + 1 < kh %}    INC LR8 1 ; INC LR9 {{(in0_d3 - kw + 1) * ((in0_d1 + 127)//128)}} ;;{% endif %}
{% endfor %}
{% if compact %}
    # Save the packed sum and its quantization residual separately.
    ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.partial}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.partial}} LR0 ; SET LR7 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.partial}} LR7 ;;
    LD.MULT.CYCLIC LR7 {{cr.partial}} LR0 ;;
    # The next weight row holds the inverse scale for the upper half.
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{cr.partial}} LR7 ; INC LR7 127 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT R1 LR5 {{cr.weights}} ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR7 64 ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% endif %}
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
{% set row_step = (stride * in0_d3 - out0_d3 * stride) * ((in0_d1 + 127)//128) %}
    INC LR1 {{stride}} ; {{'INC' if row_step >= 0 else 'DEC'}} LR6 {{row_step | abs}} ;;
    BLT.S LR1 {{cr.ends}}.H oy ;;
    HALT ;;
{% endif %}
