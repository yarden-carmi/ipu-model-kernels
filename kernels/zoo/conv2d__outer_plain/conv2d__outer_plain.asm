{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set compact = 2 <= in0_d1 <= 64 and out0_d1 <= 64 %}
{% set paired = in0_d1 == 64 and out0_d1 == 64 and kh == 3 and kw == 3 and stride == 1 and padding == 1 and in0_d2 == out0_d2 and in0_d3 == out0_d3 %}
{% macro step(reg, n) %}
{% for i in range(0, n|abs, 255) %}
    {{'INC' if n > 0 else 'DEC'}} {{reg}} {{[255, n|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}
# Convert the width-lane rows to the channel panels consumed by the dot products.
{% macro panels(tag, q) %}
{% if paired %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.partial}} LR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    INC LR8 64 ; INC LR10 128 ; SET LR3 {{cr.input_hw}}.H ;;
    SET LR4 {{cr.input_hw}}.L ; SET LR5 CR0 ;;
    DEC LR4 1 ; DEC LR3 1 ;;
panel_direct_{{tag}}:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR10 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR2 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR2 ;;
    INC LR5 1 ; BLT.S LR5 LR4 panel_direct_{{tag}} ;;
    SET LR5 CR0 ; DEC LR3 1 ; BNE LR3 CR0 panel_direct_{{tag}} ;;
    SET LR6 CR0 ;;
    INC LR6 61 ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 {% if not paired %}; DEC LR2 1{% endif %} ;;
{% if paired %}
    SET LR10 CR0 ; INC LR2 1 ;;
    INC LR10 128 ; INC LR8 64 ; MULT.EE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.partial}} LR0 ;;
{% endif %}
    SET LR3 {{cr.input_hw}}.L ;;
    DEC LR3 1 ;;
{{ step('LR6', [125, in0_d1 - 3]|min) }}
panel_y_{{tag}}:
    SET LR4 CR0 ;;
panel_x_{{tag}}:
    SET LR5 LR1 ;;
{% for block in range((in0_d1+127)//128) %}
{% set count = [128, in0_d1 - 128*block]|min %}
    SET LR7 LR9 ; LD.MULT R0 LR5 {{cr.in0}} {% if block > 0 %}; ADD LR5 LR5 {{cr.input_hw}}.H{% endif %} {% if count < 128 %}; MULT.EE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST{% endif %} ;;
{% if count > 1 %}
{% if count != [128, in0_d1]|min %}
    SET LR6 CR0 ;;
{{ step('LR6', count - 3) }}
{% endif %}
panel_c_{{tag}}_{{block}}:
    MULT.EE LR4 CR1 0 LR0 {{ds}} {{qi}} ; AGG.SUM.FIRST LR7 {{cr.full}}.H ; INC LR7 1 ; LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.input_hw}}.H ; BLT.S LR7 LR6 panel_c_{{tag}}_{{block}} ;;
{% endif %}
{% if paired %}
    MULT.EE LR4 CR1 0 LR0 {{ds}} {{qi}} ; AGG.SUM.FIRST LR7 {{cr.full}}.H ; INC LR7 1 ; ADD LR11 LR2 CR1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR11 ;;
    LD.MULT.CYCLIC LR11 {{cr.partial}} LR10 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; SET LR11 LR2 ; INC LR2 2 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR11 ;;
{% else %}
    MULT.EE LR4 CR1 0 LR0 {{ds}} {{qi}} ; AGG.SUM.FIRST LR7 {{cr.full}}.H ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.pixel}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% if in0_d1 > 128 and in0_d1 % 128 %}
    SET LR6 CR0 ; INC LR6 125 ;;
{% endif %}
    INC LR4 1 ; BLT.S LR4 LR3 panel_x_{{tag}} ;;
    INC LR1 1 ;;
    BLT.S LR1 {{cr.input_hw}}.H panel_y_{{tag}} ;;
{% endif %}
{% endmacro %}
    SET LR11 CR0 ;;
    INC LR11 255 ;;
    INC LR11 41 ;;
{% if paired %}
# The final channel also primes the next weight block. The final fetch
# stays in bounds and is discarded when the next pixel loads its bias.
{% macro dot(p, pass, mode, q, weights, skip) %}
dot_{{mode}}_{{p}}_{{pass}}:
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{ds}} ; LD.MULT R0 LR5 {{weights}} ; INC LR13 1 ; INC LR5 1 ; BLT.S LR13 LR4 dot_{{mode}}_{{p}}_{{pass}} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR15 {{ds}} ; LD.MULT R0 LR5 {{weights}} ; SET LR13 LR14 ; INC LR5 {{65 if skip else 1}} ;;
{% endmacro %}
# Two encodings per pixel, without a halo. Out-of-bounds taps share one
# zero row; guard the address before loading, not after multiplying.
{% macro pixel(t, slot, tag) %}
{% if t == 4 %}
    LD.MULT.CYCLIC LR9 {{cr.partial}} {{slot}} ;;
{% else %}
    SET LR8 CR0 ;
{% if (t//3 != 1 and in0_d2 == 1) or (t%3 != 1 and in0_d3 == 1) %}
    B edge_{{tag}} ;;
{% elif t//3 != 1 %}
    {{'BEQ LR1 LR14' if t//3 == 0 else 'BGE.S LR1 ' ~ cr.edges ~ '.H'}} edge_{{tag}} ;;
{% else %}
    {{'BEQ LR2 LR14' if t%3 == 0 else 'BGE.S LR2 ' ~ cr.edges ~ '.L'}} edge_{{tag}} ;;
{% endif %}
{% if t//3 != 1 and t%3 != 1 %}
    {{'BEQ LR2 LR14' if t%3 == 0 else 'BGE.S LR2 ' ~ cr.edges ~ '.L'}} edge_{{tag}} ;;
{% endif %}
    SET LR8 LR9 ;;
edge_{{tag}}:
    LD.MULT.CYCLIC LR8 {{cr.partial}} {{slot}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR7 64 ; INC LR10 128 ; SET LR14 CR0 ;;
    DEC LR14 1 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR4 61 ; INC LR15 63 ; SET LR9 CR0 ;;
    BEQ {{cr.qf_in0}}.L LR11 prepare_dynamic ;;
{% macro compute(mode, q, weights, skip_pairs) %}
    {{ panels(mode, q) }}
    SET LR7 LR8 ; SET LR4 LR6 ;;
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR3 LR14 ;;
    DEC LR1 1 ;;
{{ step('LR6', 1 - 2 * (in0_d3 + 1)) }}
paired_y_{{mode}}:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
paired_x_{{mode}}:
{% if mode == 'dynamic' and in0_d2 > 2 and in0_d3 > 2 %}
    BLT.S LR2 CR0 border_{{mode}} ;;
    BGE.S LR2 {{cr.edges}}.L border_{{mode}} ;;
    BLT.S LR1 CR0 border_{{mode}} ;;
    BGE.S LR1 {{cr.edges}}.H border_{{mode}} ;;
    SET LR9 LR6 ;;
    {% set center = 2 * (in0_d3 + 1) + 1 %}
    {% if center <= 255 %}
    INC LR9 {{center}} ; LD.MULT.CYCLIC LR9 {{cr.partial}} LR10 ;;
    {% else %}
    {{ step('LR9', center - 255) }}
    INC LR9 255 ; LD.MULT.CYCLIC LR9 {{cr.partial}} LR10 ;;
    {% endif %}
    MULT.RC.VE LR10 {{cr.scale_rc}} 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR12 ; SET LR5 LR12 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{weights}} ; SET LR9 LR6 ; SET LR13 LR14 ;;
    {% for p in range(5) %}
    {% for t in range(2*p, [9, 2*p+2]|min) %}
    {% set delta = 0 if t == 0 else 2 * ((t//3 - (t-1)//3) * in0_d3 + t%3 - (t-1)%3) + (1 if t%2 else -1) %}
    {% if delta > 255 %}{{ step('LR9', delta - 255) }}{% endif %}
    {% if delta %}INC LR9 {{[255, delta]|min}} ;{% endif %} LD.MULT.CYCLIC LR9 {{cr.partial}} {{'LR10' if t%2 else 'LR0'}} ;;
    {% endfor %}
    {% if p == 4 %}LD.MULT.CYCLIC LR12 {{cr.partial}} LR10 ;;
    {% endif %}
    {{ dot(p, 0, 'interior', q, weights, p in skip_pairs) }}
    {% endfor %}
    B store_{{mode}} ;;
border_{{mode}}:
{% endif %}
    SET LR9 LR6 ;;
{% if mode == 'native' %}
    INC LR9 1 ;;
    {{ pixel(0, 'LR10', 'scale_native') }}
{% else %}
    {% set offset = 2 * (in0_d3 + 1) + 1 %}
    {% for i in range(0,offset,255) %}
    INC LR9 {{ [255,offset-i]|min }} {% if i+255 >= offset %}; LD.MULT.CYCLIC LR9 {{cr.partial}} LR10{% endif %} ;;
    {% endfor %}
{% endif %}
    MULT.RC.VE LR10 {{cr.scale_rc}} 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR12 ;;
{% if mode == 'dynamic' %}
    SET LR5 LR12 ;;
    INC LR5 1 ;;
{% else %}
    SET LR5 LR0 ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{weights}} ; SET LR9 LR6 ; SET LR13 LR14 ;;
{% for p in range(5) %}
{% if p == 0 %}
    # Neither tap in the first pair exists on the top output row.
    BLT.S LR1 LR0 skip_top_{{mode}} ;;
{% else %}
    {{ step('LR9', 2 * ((2*p//3 - (2*p-1)//3) * in0_d3 + 2*p%3 - (2*p-1)%3) - 1) }}
{% endif %}
    {{ pixel(2*p, 'LR0', mode ~ '_' ~ (2*p)) }}
{% if p == 4 %}
    LD.MULT.CYCLIC LR12 {{cr.partial}} LR10 ;;
{% else %}
    {{ step('LR9', 2 * (((2*p+1)//3 - 2*p//3) * in0_d3 + (2*p+1)%3 - 2*p%3) + 1) }}
    {{ pixel(2*p+1, 'LR10', mode ~ '_' ~ (2*p+1)) }}
{% endif %}
{{ dot(p, 0, mode, q, weights, p in skip_pairs) }}
{% if p not in skip_pairs and p < 4 %}{{ dot(p, 1, mode, q, weights, false) }}{% endif %}
{% if p == 0 %}
top_ready_{{mode}}:
{% endif %}
{% endfor %}
store_{{mode}}:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR2 {{stride}} ; INC LR6 {{2*stride}} ;;
    BLT.S LR2 {{cr.ends}}.L paired_x_{{mode}} ;;
    INC LR1 {{stride}} ;;
{{ step('LR6', 2 * stride * (in0_d3 - out0_d3)) }}
    BLT.S LR1 {{cr.ends}}.H paired_y_{{mode}} ;;
    HALT ;;
skip_top_{{mode}}:
    # Advance past the skipped pair and restore the next dot's lookahead.
    INC LR9 3 ; INC LR5 127 ;;
    LD.MULT R0 LR5 {{weights}} ; INC LR5 1 ; B top_ready_{{mode}} ;;
{% endmacro %}
{{ compute('native', qi, cr.weights, [0, 1]) }}
prepare_dynamic:
    # Pack the two E2 digits into a single dynamic row before convolution.
    SET LR5 CR0 ; SET LR2 LR12 ; SET LR3 LR12 ;;
    INC LR5 255 ;;
    INC LR5 255 ;;
    INC LR5 67 ;;
    INC LR3 255 ;;
    INC LR3 255 ;;
    INC LR3 68 ;;
pack_weights:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ds}} CR15.H {{cr.partial}} LR2 ; INC LR2 1 ; BLT.S LR2 LR3 pack_weights ;;
    # Initialize the final lookahead and restore the input row whose
    # zero upper half is used by the half-row shift.
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}} CR15.H {{cr.partial}} LR2 ;;
{{ compute('dynamic', 'CR15.H', cr.partial, [0, 1, 2, 3]) }}
{% else %}
# Channel panels are already supplied in the input layout.
{% macro outer(mixed, tag, start) %}
{% set single_bias = not compact and not mixed %}
{% macro tap(y, x) %}
{% set single = not compact and (not mixed or (y*kw+x) % 2 == 0) %}
    BLT.S LR8 CR0 skip_{{tag}}_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_{{tag}}_{{y}}_{{x}} ;;
    BLT.S LR11 CR0 skip_{{tag}}_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.L skip_{{tag}}_{{y}}_{{x}} ;;
    SET LR12 LR9 ;;
{% for c in range((in0_d1 + 127)//128) %}
{% set lanes = [128, in0_d1 - c * 128] | min %}
{% if compact %}
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR13 CR0 ; SET LR15 CR0 ;;
    DEC LR13 1 ; {{'INC' if in0_d1 >= 3 else 'DEC'}} LR15 {{(in0_d1 - 3) | abs}} ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
compact_{{y}}_{{x}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR13 LR15 compact_{{y}}_{{x}} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ;;
{% else %}
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    DEC LR13 1 ; INC LR12 1 ;;
{% if lanes > 1 %}
    INC LR15 {{lanes - (3 if single else 2)}} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
{% if lanes > 1 %}
channel_{{tag}}_{{y}}_{{x}}_{{c}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 {% if single %}; BLT.S LR13 LR15 channel_{{tag}}_{{y}}_{{x}}_{{c}}{% endif %} ;;
{% if not single %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ; INC LR14 1 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; BLT.S LR14 LR15 channel_{{tag}}_{{y}}_{{x}}_{{c}} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 {% if not single %}; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0{% endif %} ;;
{% if not single %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
{% endif %}
{% endif %}
{% endfor %}
    B end_{{tag}}_{{y}}_{{x}} ;;
skip_{{tag}}_{{y}}_{{x}}:
{% if compact %}
    INC LR5 {{in0_d1}} ;;
{% elif single %}
    ADD LR5 LR5 {{cr.compact_end}}.L ;;
{% else %}
    ADD LR5 LR5 {{cr.compact_end}}.L ;;
    ADD LR5 LR5 {{cr.compact_end}}.L ;;
{% endif %}
end_{{tag}}_{{y}}_{{x}}:
{% if x + 1 < kw %}
    INC LR11 1 ; INC LR9 {{(in0_d1 + 127)//128}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
{% if compact %}    SET LR10 CR0 ;; INC LR10 64 ;;
{% endif %}
{% if padding %}    DEC LR1 {{padding}} ; DEC LR6 {{padding * (in0_d3 + 1) * ((in0_d1 + 127)//128)}} ;;{% endif %}
outer_{{tag}}:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
ox_{{tag}}:
    SET LR4 CR0 ; SET LR5 {{start}} ;;
block_{{tag}}:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; SET LR8 LR1 ; SET LR9 LR6 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
{% if not single_bias %}
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
{% endif %}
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
    BLT.S LR4 {{cr.tail}}.H full_store_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B next_pixel_{{tag}} ;;
full_store_{{tag}}:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR3 ;;
    INC LR3 1 ; B block_{{tag}} ;;
next_pixel_{{tag}}:
    INC LR2 {{stride}} ; INC LR6 {{stride * ((in0_d1 + 127)//128)}} ;;
    BLT.S LR2 {{cr.ends}}.L ox_{{tag}} ;;
{% set row_step = (stride * in0_d3 - out0_d3 * stride) * ((in0_d1 + 127)//128) %}
    INC LR1 {{stride}} ; {{'INC' if row_step >= 0 else 'DEC'}} LR6 {{row_step | abs}} ;;
    BLT.S LR1 {{cr.ends}}.H outer_{{tag}} ;;
    HALT ;;
{% endmacro %}
{% if not compact and 64 < in0_d1 <= 128 and kh * kw > 1 %}
    BEQ {{cr.qf_out0}}.L LR11 precise_outer ;;
{{ outer(false, 'native', 'CR0') }}
precise_outer:
{{ outer(true, 'precise', 'LR10') }}
{% else %}
{{ outer(false, 'native', 'CR0') }}
{% endif %}
{% endif %}
