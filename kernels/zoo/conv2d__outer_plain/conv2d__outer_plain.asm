{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set compact = cin == cout and cin in [128, 256] and groups == 1 and stride == 1 and kh == 3 and kw == 3 and padding == 1 %}
{% set normalized = compact and cin == 128 %}
{% set split = 42 if normalized else 8 %}
{% set fast64 = cin == 64 and cout <= 128 and kh == 3 and kw == 3 and stride == 1 and padding == 1 and h != 56 %}
{% set dotpath = cin != 64 and (cin > cout or cout <= 32) and cout <= 128 %}
{% set packed = cin <= 64 and cout <= 128 and kh == 3 and kw == 3 and stride == 1 and padding == 1 and h in [28, 56] %}
{% if packed %}
{% set unroll = 16 if cout % 16 == 0 else (8 if cout % 8 == 0 else 1) %}
{% macro dots(tag,split,next_y) %}
packed_dots_{{tag}}:
{% for i in range(unroll) %}
    MULT.RC.VV LR11 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR7 {{ds}} ; INC LR7 1 ; LD.MULT R0 LR1 {{cr.weights}} ; INC LR1 1 {% if not split and i + 1 == unroll %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR13 packed_dots_{{tag}}{% endif %} ;;
{% if split %}
    MULT.RC.VV LR11 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR7 {{ds}} ; LD.MULT R0 LR1 {{cr.weights}} ; INC LR1 1 {% if i + 1 == unroll %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR0 packed_dots_{{tag}}{% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro pair(tag,ax,by,bx,split,next_y,scaled=false) %}
    INC LR6 {{ax}} ; SET LR8 LR{{3+by}} ; SET LR7 CR0 ; LD.MULT.CYCLIC LR6 {{cr.plane}} LR15 ;;
    INC LR8 {{bx}} ; DEC LR7 1 ; LD.MULT.CYCLIC LR8 {{cr.skip_y if scaled else cr.plane}} LR10 ;;
    {{dots(tag,split,next_y)}}
{% endmacro %}
    INC LR10 128 ; INC LR11 64 ; INC LR14 2 ;;
    SET LR0 {{cr.ends}} ;;
    ADD LR0 LR0 {{cr.ends}} ;;
    MULT.VE LR15 CR0 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; DEC LR8 1 ;;
packed_zero:
    INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.plane}} LR8 ; BLT.S LR8 LR0 packed_zero ;;
    SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR12 {{cr.input_hw}}.L ;;
    INC LR12 2 ;;
packed_y:
    SET LR2 CR0 ;;
packed_x:
    LD.MULT R0 LR8 {{cr.in0}} ;;
    MULT.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR2 1 ;;
    MULT.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.STRIDE 64 off on LR14 ; INC LR12 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.plane}} LR12 ;;
    MULT.VE LR15 {{cr.blocks}} 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.skip_y}} LR12 ; BLT.S LR2 {{cr.input_hw}}.L packed_x ;;
    INC LR6 1 ; INC LR12 2 ;;
    BLT.S LR6 {{cr.input_hw}}.H packed_y ;;
    SET LR2 CR0 ;;
    SET LR14 {{cr.input_hw}}.L ;;
    INC LR14 2 ;;
    SET LR3 CR0 ; SET LR4 LR14 ;;
    ADD LR5 LR14 LR14 ;;
{% if cout >= 2 %}    INC LR13 {{cout - 2}} ;;{% else %}    DEC LR13 1 ;;{% endif %}
    SET LR0 LR13 ;;
    INC LR0 1 ;;
packed_oy:
    SET LR2 CR0 ;;
packed_ox:
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD ; INC LR1 1 ; SET LR6 LR3 ; LD.MULT R0 LR1 {{cr.weights}} ;;
    {{pair(1,1,2,1,true,1)}}
    {{pair(2,0,1,2,true,0)}}
    {{pair(3,2,2,0,true,0)}}
    {{pair(4,0,2,2,false,1)}}
    {{pair(5,1,1,1,false,0,true)}}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR9 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR9 1 ; INC LR2 1 ; BLT.S LR2 {{cr.scratch_or_xend}} packed_ox ;;
    INC LR3 2 ; INC LR4 2 ; INC LR5 2 ; BLT.S LR9 {{cr.nout}} packed_oy ;;
    HALT ;;
{% elif dotpath %}
{# A single in-place channel row holds each tap. In the interior the final
   dot of a tap also loads the next input row; borders keep the checked path. #}
{% set interior = cin <= 128 and kh == 3 and kw == 3 and stride == 1 and padding == 1 %}
{% set panels = interior and cin == 96 and cout >= 16 %}
{# Eight 96-channel taps fill six 128-lane dot panels. Keep vertical
   neighbors together where possible, and read the center tap directly.
   Only the interior uses the packed panels; borders skip absent taps. #}
{% set taps = [(0,0),(1,0),(2,0),(0,1),(2,1),(0,2),(1,2),(2,2),(1,1)] %}
{% set shifts = [0,-96,32,-64,64,-32,0,-96,32,-64,64,-32] %}
{% set sources = [0,1,1,2,2,3,4,5,5,6,6,7,7] %}
{% macro step(reg, delta) %}
{% if delta %} ; {{'INC' if delta > 0 else 'DEC'}} {{reg}} {{delta | abs}}{% endif %}
{% endmacro %}
{% macro panel_part(i) %}
{% set y,x = taps[sources[i]] %}
{% set ny,nx = taps[sources[i+1]] %}
{% set delta = (ny-y)*in0_d3+nx-x %}
{# Select exactly the contributing lanes, including when the window
   overlaps an unrelated cyclic slot. Load the next source one ahead. #}
    LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1 {{step('LR8', shifts[i] - shifts[i-1] if i else 0)}} {{step('LR6', 1 if i and i % 2 == 0 else 0)}} ;;
    MULT.RC.VV LR8 R0 0 LR15 {{ds}} {{qi}} ; {{'ACC.ADD' if i % 2 else 'ACC.ADD.FIRST'}}{% if i % 2 %} ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.scratch_or_xend}} LR6{% endif %}{% if delta %} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR5 {{step('LR9', delta)}}{% endif %} ;;
{% endmacro %}
{% macro interior_tap(y,x) %}
    LD.MULT R0 LR4 {{cr.weights}} ; SET LR11 {{cr.full}}.H ;;
interior_lane_{{y}}_{{x}}:
    MULT.RC.VV LR15 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR11 {{ds}} ; INC LR11 1 ; LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ; BLT.S LR11 LR12 interior_lane_{{y}}_{{x}} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR11 {{ds}} ; INC LR11 1 ; INC LR4 1 {% if y != 2 or x != 2 %}; LD.MULT.CYCLIC LR9 {{cr.in0}} LR15 ; INC LR9 {{1 if x < 2 else in0_d3 - 2}}{% endif %} ;;
{% endmacro %}
{% if cout >= 3 %}    INC LR12 {{cout - 3}} ;;{% else %}    DEC LR12 {{3 - cout}} ;;{% endif %}
{% if interior and cout > 1 %}
    SET LR3 {{cr.input_hw}}.L ; SET LR10 {{cr.input_hw}}.H ;;
    DEC LR3 2 ; DEC LR10 2 ;;
{% endif %}
{% if padding %}    DEC LR0 {{padding}} ; DEC LR1 {{padding * (in0_d3 + 1)}} ;;{% endif %}
dot_oy:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
dot_ox:
{% if interior and cout > 1 %}
    BLT.S LR0 CR0 dot_border ;;
    BGE.S LR0 LR10 dot_border ;;
    BLT.S LR2 CR0 dot_border ;;
    BGE.S LR2 LR3 dot_border ;;
dot_interior:
{% if panels %}
    SET LR7 CR0 ; SET LR6 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ; SET LR9 LR1 ; SET LR8 CR0 ;;
    INC LR8 128 ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR5 ;;
{% for i in range(0, 16 * cout, 255) %}    INC LR7 {{[255, 16 * cout - i] | min}} ;;{% endfor %}
{% for i in range(12) %}{{panel_part(i)}}{% endfor %}
    SET LR4 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
{% for i in range(0, 1 + 9 * cout, 255) %}    INC LR4 {{[255, 1 + 9 * cout - i] | min}} ;;{% endfor %}
    MULT.RC.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
    SET LR7 CR0 ;; INC LR7 6 ;;
panel_dot:
    LD.MULT.CYCLIC LR6 {{cr.scratch_or_xend}} LR15 ;;
panel_lanes_setup:
    LD.MULT R0 LR4 {{cr.weights}} ; SET LR11 {{cr.full}}.H ;;
panel_lanes:
    MULT.RC.VV LR15 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR11 {{ds}} ; INC LR11 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.weights}} ; BLT.S LR11 LR12 panel_lanes ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR11 {{ds}} ; INC LR11 1 ; INC LR4 1 ; INC LR6 1 ;;
    BLT.S LR6 LR7 panel_dot ;;
    BNE LR6 LR7 panel_finished ;;
    SET LR9 LR1 ; INC LR6 1 ;;
    INC LR9 {{in0_d3 + 1}} ;;
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR15 ; B panel_lanes_setup ;;
panel_finished:
{% else %}
    SET LR4 CR0 ; SET LR9 LR1 ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR15 ; INC LR4 1 ;;
{% for y in range(3) %}{% for x in range(3) %}{{interior_tap(y,x)}}{% endfor %}{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR13 ; INC LR1 1 ; INC LR2 1 ;;
    INC LR13 1 ; BLT.S LR2 LR3 dot_interior ;;
dot_border:
{% endif %}
    SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ;;
dot_ky:
    ADD LR7 LR0 LR5 ; SET LR6 CR0 ;;
    BLT.S LR7 CR0 dot_skip_row ;;
    BGE.S LR7 {{cr.input_hw}}.H dot_skip_row ;;
{% for x in range(kw) %}
    ADD LR8 LR2 LR6 ;;
    BLT.S LR8 CR0 dot_skip_{{x}} ;;
    BGE.S LR8 {{cr.input_hw}}.L dot_skip_{{x}} ;;
    ADD LR9 LR14 LR6 ;;
{% if (in0_d1 + 127)//128 > 1 %}
    SET LR7 LR9 ;;
{% for i in range((in0_d1 + 127)//128 - 1) %}    ADD LR9 LR9 LR7 ;;{% endfor %}
{% endif %}
    SET LR7 {{cr.plane}} ;;
dot_chunk_{{x}}:
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR15 ;;
    LD.MULT R0 LR4 {{cr.weights}} ; SET LR11 {{cr.full}}.H ;;
{% if cout > 1 %}
dot_lane_{{x}}:
    MULT.RC.VV LR15 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR11 {{ds}} ; INC LR11 1 ; LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ; BLT.S LR11 LR12 dot_lane_{{x}} ;;
{% endif %}
    MULT.RC.VV LR15 R0 0 LR15 {{ds}} {{qi}} ; AGG.SUM LR11 {{ds}} ; INC LR4 1 ; INC LR11 1 ;;
    DEC LR7 1 ; INC LR9 1 ; BNE LR7 CR1 dot_chunk_{{x}} ;;
    B dot_next_{{x}} ;;
dot_skip_{{x}}:
    ADD LR4 LR4 {{cr.skip_y}}.L ;;
dot_next_{{x}}:
{% if x + 1 < kw %}    INC LR6 1 ;;{% endif %}
{% endfor %}
    B dot_next_row ;;
dot_skip_row:
{% for x in range(kw) %}    ADD LR4 LR4 {{cr.skip_y}}.L ;;{% endfor %}
dot_next_row:
{% if kh == kw %}
    INC LR5 1 ; INC LR14 {{in0_d3}} {% if kh > 1 %}; BLT.S LR5 {{cr.skip_y}}.H dot_ky{% endif %} ;;
{% else %}
    INC LR5 1 ; INC LR14 {{in0_d3}} ;;
{% if kh > 1 %}    SET LR8 CR0 ;;
    INC LR8 {{kh}} ;;
    BLT.S LR5 LR8 dot_ky ;;{% endif %}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR13 ;;
    INC LR13 1 ; INC LR1 {{stride}} ; INC LR2 {{stride}} ;;
    BLT.S LR2 {{cr.ends}}.L dot_ox ;;
{% set delta = stride * (in0_d3 - out0_d3) %}
{% if delta > 0 %}    INC LR1 {{delta}} ;;{% elif delta < 0 %}    DEC LR1 {{-delta}} ;;{% endif %}
    INC LR0 {{stride}} ;;
    BLT.S LR0 {{cr.ends}}.H dot_oy ;;
    HALT ;;
{% elif fast64 %}
    DEC LR0 1 ; DEC LR1 {{w + 1}} ;;
fast_oy:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
fast_ox:
    BLT.S LR0 CR0 fast_slow ;;
    BLT.S LR2 CR0 fast_slow ;;
    SET LR7 {{cr.input_hw}}.H ;;
    DEC LR7 2 ;;
    BGE.S LR0 LR7 fast_slow ;;
    SET LR7 {{cr.input_hw}}.L ;;
    DEC LR7 2 ;;
    BGE.S LR2 LR7 fast_slow ;;
    SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    SET LR9 LR1 ; SET LR7 CR0 ;;
    LD.MULT R0 LR9 {{cr.in0}} ; INC LR7 61 ;;
{% macro fast_tap(y,x) %}
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
fast_channel_{{y}}_{{x}}:
    MULT.RC.VE LR15 LR11 0 LR15 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ; INC LR4 1 ; INC LR11 1 ; BLT.S LR11 LR7 fast_channel_{{y}}_{{x}} ;;
    MULT.RC.VE LR15 LR11 0 LR15 {{ds}} {{qi}} ; ACC.ADD ; INC LR11 1 ; INC LR4 1 {% if not (y == 2 and x == 2) %}; LD.MULT R0 LR9 {{cr.in0}} ; INC LR9 {{1 if x < 2 else w - 2}}{% endif %} ;;
{% endmacro %}
{% for y in range(3) %}{% for x in range(3) %}{{fast_tap(y,x)}}{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR13 ;;
    INC LR13 1 ; B fast_advance ;;
fast_slow:
    SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ;;
fast_ky:
    ADD LR7 LR0 LR5 ;;
    BLT.S LR7 CR0 fast_skiprow ;;
    BGE.S LR7 {{cr.input_hw}}.H fast_skiprow ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 3 ;;
fast_kx:
    ADD LR8 LR2 LR6 ;;
    BLT.S LR8 CR0 fast_skip ;;
    BGE.S LR8 {{cr.input_hw}}.L fast_skip ;;
    ADD LR9 LR14 LR6 ; SET LR11 CR0 ;;
    LD.MULT R0 LR9 {{cr.in0}} ; DEC LR11 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
{% macro fast_lane(last) %}
    MULT.RC.VE LR15 LR11 0 LR15 {{ds}} {{qi}} ; ACC.ADD {% if not last %}; LD.MULT.CYCLIC LR4 {{cr.weights}} LR15{% endif %} ; INC LR4 1 ; INC LR11 1 ;;
{% endmacro %}
{% for half in range(2) %}{% for i in range(32) %}{{fast_lane(half == 1 and i == 31)}}{% endfor %}{% endfor %}
fast_next:
    INC LR6 1 ;;
    BLT.S LR6 LR7 fast_kx ;;
fast_kyadvance:
    INC LR5 1 ; SET LR7 CR0 ;;
    INC LR14 {{w}} ;;
    INC LR7 3 ;;
    BLT.S LR5 LR7 fast_ky ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR13 ;;
    INC LR13 1 ; B fast_advance ;;
fast_skip:
    INC LR4 64 ; B fast_next ;;
fast_skiprow:
    INC LR4 192 ; B fast_kyadvance ;;
fast_advance:
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{cr.ends}}.L fast_ox ;;
    INC LR1 {{w - out0_d3}} ; INC LR0 1 ;;
    BLT.S LR0 {{cr.ends}}.H fast_oy ;;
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
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    DEC LR13 1 ; INC LR12 1 ;;
{% if lanes > 1 %}
    INC LR15 {{split - 2 if compact else lanes - 2}} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
{% if lanes > 1 %}
channel_{{y}}_{{x}}_{{c}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; INC LR14 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR14 LR15 channel_{{y}}_{{x}}_{{c}} ;;
{% endif %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
{% if compact %}
    SET LR13 CR0 ; SET LR15 CR0 ; INC LR5 0 ;;
    INC LR13 {{split}} ; INC LR15 127 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
compact_{{y}}_{{x}}_{{c}}:
    SET LR14 LR13 ; INC LR13 1 ; INC LR5 1 ; MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR13 LR15 compact_{{y}}_{{x}}_{{c}} ;;
{% endif %}
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    ADD LR5 LR5 {{cr.nout if compact else cr.skip_y}} ;;
{% if compact %}    INC LR5 {{split * (cin // 128)}} ;;{% endif %}
end_{{y}}_{{x}}:
{% if x + 1 < kw %}
    INC LR11 1 ; ADD LR9 LR9 {{cr.plane}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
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
{% if normalized %}
    # Retain the rounding residual before restoring the channel scales.
    ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.scratch_or_xend}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.scratch_or_xend}} LR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR7 1 ; INC LR10 128 ; MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.scratch_or_xend}} LR7 ;;
    LD.MULT.CYCLIC LR7 {{cr.scratch_or_xend}} LR10 ;;
    LD.MULT R0 LR5 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT R0 LR5 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% endif %}
    INC LR4 1 ;;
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
    INC LR1 {{stride}} ; {{'INC' if row_step >= 0 else 'DEC'}} LR6 {{row_step | abs}} ;;
    BLT.S LR1 {{cr.ends}}.H oy ;;
    HALT ;;
{% endif %}
