{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set compact = 2 <= in0_d1 <= 64 and out0_d1 <= 64 %}
{% set paired = in0_d1 == 64 and out0_d1 == 64 and kh == 3 and kw == 3 and stride == 1 and padding == 1 %}
{% if paired %}
# The final channel also primes the next weight block. The final fetch
# stays in bounds and is discarded when the next pixel loads its bias.
{% macro dot(p, pass, mode, q, weights, skip) %}
dot_{{mode}}_{{p}}_{{pass}}:
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{ds}} ; LD.MULT R0 LR5 {{weights}} ; INC LR13 1 ; INC LR5 1 ; BLT.S LR13 LR4 dot_{{mode}}_{{p}}_{{pass}} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR15 {{ds}} ; LD.MULT R0 LR5 {{weights}} ; SET LR13 LR14 ; INC LR5 {{64 if skip else 1}} ;;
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
    # Clear only the halo. The copy below writes every interior scratch row.
{% set halo_width = 2 * (in0_d3 + 2) %}
    SET LR9 LR14 ; SET LR8 LR11 ;;
{% if halo_width - 1 > 255 %}
    DEC LR11 255 ;;
{% endif %}
    DEC LR11 {{(halo_width - 1) - (255 if halo_width - 1 > 255 else 0)}} ;;
clear_top_bottom:
    ACTIVATE.QUANTIZE identity {{ds}} CR15.H {{cr.partial}} LR9 ; INC LR9 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}} CR15.H {{cr.partial}} LR11 ; INC LR11 1 ; BLT.S LR11 LR8 clear_top_bottom ;;
    SET LR8 CR0 ;;
{% macro clear_side() %}
{% for row in range(2) %}
    ACTIVATE.QUANTIZE identity {{ds}} CR15.H {{cr.partial}} LR9 ; INC LR9 1 ;;
{% endfor %}
{% endmacro %}
clear_sides:
{{ clear_side() }}
{% if in0_d3 == 128 %}    INC LR9 1 ;;{% endif %}
    INC LR9 {{[255, 2 * in0_d3] | min}} ;;
{{ clear_side() }}
    INC LR8 1 ;;
    BLT.S LR8 {{cr.input_hw}}.H clear_sides ;;
    SET LR9 LR14 ; SET LR6 LR14 ; SET LR8 CR1 ;;
{% set copy_start = 2 * (in0_d3 + 3) %}
{% if copy_start > 255 %}    INC LR6 255 ;;{% endif %}
    INC LR6 {{copy_start - 255 if copy_start > 255 else copy_start}} ; BEQ {{cr.qf_in0}}.L {{cr.skip_y}}.H prepare_dynamic ;;
{% macro compute(mode, q, weights, skip_pairs) %}
copy_y_{{mode}}:
    SET LR11 CR0 ;;
copy_x_{{mode}}:
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR10 ; INC LR9 1 ; INC LR11 1 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR6 ; INC LR6 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.partial}} LR6 ; INC LR6 1 ; BLT.S LR11 {{cr.input_hw}}.L copy_x_{{mode}} ;;
    INC LR6 4 ; INC LR8 1 ; BLT.S LR8 {{cr.input_hw}}.H copy_y_{{mode}} ;;
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR3 LR12 ;;
    INC LR3 255 ;;
    INC LR3 255 ;;
    INC LR3 71 ;;
{% if padding %}    DEC LR1 {{padding}} ;;
{% else %}    INC LR6 {{2 * (in0_d3 + 3)}} ;;{% endif %}
paired_y_{{mode}}:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{padding}} ;;{% endif %}
paired_x_{{mode}}:
    SET LR9 LR6 ;;
{% if mode == 'native' %}
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.partial}} LR10 ;;
{% else %}
    {% set offset = 2 * (in0_d3 + 3) + 1 %}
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
{% if p == 0 %}    LD.MULT.CYCLIC LR9 {{cr.partial}} LR0 ;;
{% else %}{{ pixel(2*p, 2*p-1, 'LR0') }}{% endif %}
{% if p == 4 %}
    LD.MULT.CYCLIC LR12 {{cr.partial}} LR10 ;;
{% else %}{{ pixel([2*p+1, 8] | min, 2*p, 'LR10') }}{% endif %}
{{ dot(p, 0, mode, q, weights, p in skip_pairs) }}
{% if p in skip_pairs %}    LD.MULT R0 LR5 {{weights}} ; INC LR5 1 ;;
{% elif p < 4 %}{{ dot(p, 1, mode, q, weights, false) }}{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{qo}} {{cr.partial}} LR3 ; INC LR3 1 ; INC LR2 {{stride}} ; INC LR6 {{2*stride}} ;;
    BLT.S LR2 {{cr.ends}}.L paired_x_{{mode}} ;;
{% set step = 2 * stride * (in0_d3 + 2 - out0_d3) %}
    INC LR1 {{stride}} ; {{'INC' if step >= 0 else 'DEC'}} LR6 {{step | abs}} ;;
    BLT.S LR1 {{cr.ends}}.H paired_y_{{mode}} ;;
    SET LR9 LR12 ; SET LR6 LR14 ; SET LR10 CR0 ;;
    INC LR9 255 ;; INC LR9 255 ;; INC LR9 71 ; INC LR10 128 ;;
{% if out0_d3 % 2 %}    SET LR5 CR0 ; SET LR8 CR0 ;; INC LR8 {{out0_d3}} ;;{% endif %}
pack_output_{{mode}}:
{% if out0_d3 % 2 %}
    INC LR5 1 ;;
    BGE.S LR5 LR8 pack_last_{{mode}} ;;
    INC LR5 1 ;;
{% endif %}
    LD.MULT.CYCLIC LR9 {{cr.partial}} LR0 ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{cr.partial}} LR10 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qo}} ; ACC.ADD.FIRST ;;
    SET LR7 CR0 ;; INC LR7 64 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ds}} {{qo}} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR6 ; INC LR6 1 ; BLT.S LR9 LR3 pack_output_{{mode}} ;;
{% if out0_d3 % 2 %}
    HALT ;;
pack_last_{{mode}}:
    LD.MULT.CYCLIC LR9 {{cr.partial}} LR0 ; INC LR9 1 ; SET LR5 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qo}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR6 ; INC LR6 1 ; BLT.S LR9 LR3 pack_output_{{mode}} ;;
{% endif %}
    HALT ;;
{% endmacro %}
{{ compute('native', qi, cr.weights, [0]) }}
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
    # Initialize the final lookahead, and restore the zero-padded cyclic
    # slot used to shift the input by half a row.
    LD.MULT.CYCLIC LR0 {{cr.in0}} LR0 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}} CR15.H {{cr.partial}} LR2 ;;
{{ compute('dynamic', 'CR15.H', cr.partial, [2, 3]) }}
{% else %}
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
    ADD LR5 LR5 {{cr.skip_y}}.L ;;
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
    BEQ {{cr.qf_out0}}.L {{cr.skip_y}}.H precise_outer ;;
{{ outer(false, 'native', 'CR0') }}
precise_outer:
{{ outer(true, 'precise', 'LR10') }}
{% else %}
{{ outer(false, 'native', 'CR0') }}
{% endif %}
{% endif %}
