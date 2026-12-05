{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set compact = cin == cout and cin in [64, 128, 256] and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% set normalized = compact and cin in [64, 128] %}
{% set split = (51 if cin == 64 else 0) if normalized else 8 %}
{% set chunks = (in0_d1 + 127)//128 %}
{% macro step(reg, delta) %}{{'INC' if delta >= 0 else 'DEC'}} {{reg}} {{[255, delta | abs] | min}}{% endmacro %}
{% macro step_rest(reg, delta) %}
{% for offset in range(255, delta | abs, 255) %}
    {{step(reg, delta - offset if delta > 0 else delta + offset)}} ;;
{% endfor %}
{% endmacro %}
{% macro advance_tap(x) %}
{% if x + 1 < kw %} ; INC LR11 1 ; ADD LR9 LR9 {{cr.plane}}{% endif %}
{% endmacro %}
{% macro tap(y, x) %}
{% if compact and split == 0 %}
    SET LR13 CR0 ; SET LR15 CR0 ; BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    INC LR15 {{in0_d1 - 1}} ; BGE.S LR11 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
    LD.MULT R0 LR9 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
compact_{{y}}_{{x}}_0:
    SET LR14 LR13 ; INC LR13 1 ; INC LR5 1 ; MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR13 LR15 compact_{{y}}_{{x}}_0 ;;
{% if x + 1 < kw %}    INC LR11 1 ; ADD LR9 LR9 {{cr.plane}} ;;{% endif %}
end_{{y}}_{{x}}:
{% else %}
    SET LR12 LR9 ; BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
{% for c in range(chunks) %}
{% set lanes = [128, in0_d1 - c * 128] | min %}
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
{% if not compact or split > 0 %}
    DEC LR13 1 ; INC LR12 1 {% if lanes > 1 and (not compact or split >= 2) %}; INC LR15 {{split - 2 if compact else lanes - 2}}{% endif %} ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
{% if lanes > 1 and (not compact or split >= 2) %}
channel_{{y}}_{{x}}_{{c}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; INC LR14 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR14 LR15 channel_{{y}}_{{x}}_{{c}} ;;
{% endif %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 {% if not compact and c + 1 == chunks %}{{advance_tap(x)}}{% endif %} ;;
{% else %}
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
{% endif %}
{% if compact %}
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR13 {{split}} ; INC LR15 {{lanes - 1}} {% if split > 0 %}; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0{% endif %} ;;
compact_{{y}}_{{x}}_{{c}}:
    SET LR14 LR13 ; INC LR13 1 ; INC LR5 1 ; MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR13 LR15 compact_{{y}}_{{x}}_{{c}} ;;
{% endif %}
{% endfor %}
{% if compact and x + 1 < kw %}    INC LR11 1 ; ADD LR9 LR9 {{cr.plane}} ;;{% endif %}
end_{{y}}_{{x}}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
{% if padding %}
{% set origin = -padding * (in0_d3 + 1) * chunks %}
    DEC LR1 {{padding}} ; {{step('LR6', origin)}} ;;
    {{step_rest('LR6', origin)}}
{% endif %}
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
{% if compact and cin == 128 %}
    SET LR7 CR0 ; BLT.S LR1 CR0 normal_taps ;;
    INC LR7 {{in0_d2 - 2}} ; BLT.S LR2 CR0 normal_taps ;;
    BGE.S LR1 LR7 normal_taps ;;
    BGE.S LR2 LR7 normal_taps ;;
    SET LR9 LR6 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    DEC LR9 1 ; INC LR13 127 ; INC LR15 126 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
{% for y in range(3) %}
{% for x in range(3) %}
    DEC LR13 128 ; INC LR9 {{1 if x or y == 0 else in0_d3 - 2}} ; LD.MULT R0 LR9 {{cr.in0}} ;;
fast_{{y}}_{{x}}:
    INC LR13 1 ; INC LR5 1 ; MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR13 LR15 fast_{{y}}_{{x}} ;;
{% endfor %}
{% endfor %}
    B finished_taps ;;
normal_taps:
{% endif %}
{% for y in range(kh) %}
    SET LR11 LR2 ; BLT.S LR8 CR0 skip_row_{{y}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_row_{{y}} ;;
{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}
{% if y + 1 < kh %}
{% set row_delta = (in0_d3 - kw + 1) * chunks %}
    INC LR8 1 ; {{step('LR9', row_delta)}} ;;
    {{step_rest('LR9', row_delta)}}
{% endif %}
{% if y + 1 < kh %}end_row_{{y}}:{% endif %}
{% endfor %}
{% if compact and cin == 128 %}
    NOP ;;
finished_taps:
{% endif %}
{% if normalized %}
    # Retain the rounding residual before restoring the channel scales.
    ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.partial}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.partial}} LR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR7 1 ; INC LR10 128 ; MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.partial}} LR7 ;;
    LD.MULT.CYCLIC LR7 {{cr.partial}} LR10 ;;
    LD.MULT R0 LR5 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT R0 LR5 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR4 1 ;;
{% endif %}
{% if not normalized %}    INC LR4 1 ;;{% endif %}
    BLT.S LR4 {{cr.blocks}} full_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B next_pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR3 ;;
{% if compact and cin == 256 %}
{% for i in range((9 * (cin - split * 2)) // (2 * cin)) %}    ADD LR5 LR5 {{cr.skip_y}} ;;{% endfor %}
    INC LR5 {{(9 * (cin - split * 2)) % (2 * cin)}} ;;
{% endif %}
    INC LR3 1 ; B block ;;
next_pixel:
    INC LR2 {{stride}} ; INC LR6 {{stride * ((in0_d1 + 127)//128)}} ;;
    BLT.S LR2 {{cr.ends}}.L ox ;;
{% set row_step = (stride * in0_d3 - out0_d3 * stride) * ((in0_d1 + 127)//128) %}
    INC LR1 {{stride}} ; {{step('LR6', row_step)}} ;;
    {{step_rest('LR6', row_step)}}
    BLT.S LR1 {{cr.ends}}.H oy ;;
    HALT ;;
{% macro skip_weights() %}
    ADD LR5 LR5 {{cr.in0_d1 if compact else cr.skip_y}} ;;
{% if compact %}    INC LR5 {{split * chunks}} ;;{% endif %}
{% endmacro %}
{% for y in range(kh) %}
{% for x in range(kw) %}
skip_{{y}}_{{x}}:
    {{skip_weights()}}
{% if x + 1 < kw %}    INC LR11 1 ; ADD LR9 LR9 {{cr.plane}} ;;{% endif %}
    B end_{{y}}_{{x}} ;;
{% endfor %}
skip_row_{{y}}:
{% for x in range(kw) %}    {{skip_weights()}}{% endfor %}
{% if y + 1 < kh %}
    INC LR8 1 ; {{step('LR9', in0_d3 * chunks)}} ;;
    {{step_rest('LR9', in0_d3 * chunks)}}
{% endif %}
    B {{'end_row_' ~ y if y + 1 < kh else 'end_' ~ y ~ '_' ~ (kw - 1)}} ;;
{% endfor %}
