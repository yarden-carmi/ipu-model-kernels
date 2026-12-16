{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 if cin == groups == cout else cout %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set tq = iq %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set full_window = dw and in0_d3 >= kw and not short_sweep %}
{% set clip_y = false %}
{% set center = clip_y and in0_d3 >= kw and padding > 0 %}
{% set digits = 4 %}
{% macro bounded(x) %}{{ '0' if short_sweep and x >= padding and out0_d3 - 1 + x - padding < in0_d3 else '1' }}{% endmacro %}
{% set samples = 128 %}
{# The pixel-major scratch mixes channels with different magnitudes. Carry
   residuals so that large values in one channel do not erase another. #}
{% set stage_digits = 7 %}
{% macro products(tag, n) %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.weights}} ; INC LR15 1 ;;
{% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR0 {{ds}}
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro number(reg, n) %}
    SET {{reg}} CR0 ;;
{% if n > 8160 %}
{% for i in range(16) %}
{% if n >= 2 ** (15-i) %}
    ADD {{reg}} {{reg}} {{reg}} ;;
{% if (n // (2 ** (15-i))) % 2 %}    INC {{reg}} 1 ;;{% endif %}
{% endif %}
{% endfor %}
{% else %}
{% for i in range((n + 254) // 255) %}
    INC {{reg}} {{[255, n - 255*i]|min}} ;;
{% endfor %}
{% endif %}
{% endmacro %}

{% macro xstep(reg, multiplier=1) %}
{% for i in range((ib * in0_d2 * multiplier + 254) // 255) %}
    INC {{reg}} {{[255, ib * in0_d2 * multiplier - 255 * i]|min}} ;;
{% endfor %}
{% endmacro %}

{% macro tap(x) %}
{% if dw %}
{% if bounded(x) == '1' %}
{% if not short_sweep or x < padding %}
{% if short_sweep and out0_d3 - 1 + x - padding < in0_d3 %}
    BLT.S LR14 CR0 skip_x{{x}} ; LD.MULT R0 LR9 {{cr.weights}} ;;
{% else %}
    BLT.S LR14 CR0 skip_x{{x}} ;;
{% endif %}
{% endif %}
{% if not short_sweep or out0_d3 - 1 + x - padding >= in0_d3 %}
    BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} ; LD.MULT R0 LR9 {{cr.weights}} ;;
{% endif %}
{% endif %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ; INC LR14 1 ;;
{% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    ; INC LR9 {{5 - digits if loop.last else 1}}
    {% if not loop.last or (x + 1 < kw and bounded(x + 1) == '0') %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %}
    ;;
{% endfor %}
    {{xstep('LR15')}}
{% if bounded(x) == '1' %}
next_x{{x}}:
{% endif %}
{% else %}
    BLT.S LR14 CR0 skip_x{{x}} ;;
    BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} ;;
    SET LR11 LR15 ;;
{% for b in range(ib) %}
    {{products(x ~ '_' ~ b, [128, cin - b*128]|min)}}
{% endfor %}
    SET LR15 LR11 ;;
    B advance_x{{x}} ;;
skip_x{{x}}:
    ADD LR9 LR9 {{cr.tapstep}}.L ;;
advance_x{{x}}:
    INC LR14 1 ;;
    {{xstep('LR15')}}
{% endif %}
{% endmacro %}

{# A complete horizontal window needs no per-tap coordinate checks.
   Advance the input pointer alongside the last digit of each tap. #}
{% macro horizontal_window() %}
{% for x in range(kw) %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
{% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    {% if x != kw - 1 or not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %}
    ; INC LR9 {{5 - digits if loop.last else 1}}
    {% if loop.last and x == kw - 1 %}
    {% if center %}; INC LR13 1 ; ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 center_y
    {% else %}; B next_y{% endif %}
    {% endif %} ;;
{% endfor %}
{% if x != kw - 1 %}{{xstep('LR15')}}{% endif %}
{% endfor %}
{% endmacro %}

{# Retain the seed's centered sub-bin LUT sweep. #}
{% macro activate(tag, active) %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% if act_out0 in ['sigmoid', 'tanh'] %}
    ACTIVATE.QUANTIZE identity {{active}} {{iq}} {{cr.samples}} LR0 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; INC LR11 4 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; SET LR11 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{active}} {{oq}} {{cr.samples}} LR0 ; INC LR12 {{samples-2}} ;;
sample_{{tag}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{active}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR12 sample_{{tag}} ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR12 sum_{{tag}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% endmacro %}

{% macro gather_pixel(repeat='') %}
{% for d in range(stage_digits) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{tq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.one_ds}}.L
    {% if loop.first %}; INC LR5 1{% endif %}
    {% if loop.last %}; ADD LR6 LR6 LR10
    {% if repeat %}; LD.MULT R0 LR6 {{cr.tmpout}} ; BLT.S LR5 LR7 {{repeat}}{% endif %}
    {% else %}; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmpout}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro gather(tag, count, active) %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
    DEC LR5 1 ; LD.MULT R0 LR6 {{cr.tmpout}} {% if count > 2 %}; INC LR7 {{count - 2}}{% endif %} ;;
{% if count > 1 %}
gather_{{tag}}:
    {{gather_pixel('gather_' ~ tag)}}
{% endif %}
    {{gather_pixel()}}
    {{activate(tag, active)}}
    ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.out0}} LR4 ; INC LR4 1 ;;
{% endmacro %}

{% macro packed_group(tag, height) %}
{% set pixels = height * out0_d3 %}
{% set full = pixels // 128 %}
{% set tail = pixels % 128 %}
{% set zeros = (9 * out0_d3 + 127) // 128 - (pixels + 127) // 128 %}
{% if full %}
    {{number('LR14', full)}}
full_{{tag}}:
    {{gather(tag ~ '_full', 128, ds)}}
    DEC LR14 1 ;;
    BNE LR14 CR0 full_{{tag}} ;;
{% endif %}
{% if tail %}
    {{gather(tag ~ '_tail', tail, (cr.pitch if height == 9 else cr.tapstep) ~ '.H')}}
{% endif %}
{% if zeros %}
    {{number('LR14', zeros)}}
zero_{{tag}}:
    ACTIVATE.QUANTIZE identity {{cr.one_ds}}.H {{oq}} {{cr.out0}} LR4 ; INC LR4 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 zero_{{tag}} ;;
{% endif %}
{% endmacro %}

{# Pack the channel vectors of one or two pixels into the consumer's rows.
   Scratch is pixel-major, each pixel occupying ob channel blocks. #}
{% macro linear_segment(tag, count, active) %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{number('LR7', count)}}
    LD.MULT R0 LR6 {{cr.tmpout}} ;;
linear_{{tag}}:
{% for d in range(stage_digits) %}
    MULT.EE {{'LR2' if dw else 'LR0'}} CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.one_ds}}.L {% if loop.first %}; INC LR5 1{% endif %}{% if not loop.last %}; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmpout}}{% else %}; ADD LR6 LR6 {{cr.pitch}}.H ; DEC LR7 1{% endif %} ;;
{% endfor %}
    BNE LR7 CR0 linear_{{tag}} ; LD.MULT R0 LR6 {{cr.tmpout}} ;;
    SET LR13 LR6 ;;
    {{activate(tag, active)}}
    SET LR6 LR13 ; ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.out0}} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}

{% macro linear_group(tag, height) %}
{% set pixels = height * out0_d3 %}
{% if pixels >= 128 %}
    {{linear_segment(tag ~ '_full', 128, ds)}}
{% endif %}
{% if pixels % 128 %}
    {{linear_segment(tag ~ '_tail', pixels % 128, cr.tapstep ~ '.H' if height == 14 else cr.one_ds ~ '.H')}}
{% endif %}
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
{% for z in range(8 - (pixels + 127) // 128) %}
    ACTIVATE.QUANTIZE identity {{cr.window_end}}.H {{oq}} {{cr.out0}} LR4 ;;
    INC LR4 1 ;;
{% endfor %}
{% endmacro %}

{% macro output_group(tag, pixels) %}
{% set nrows = (2 * cout + 127) // 128 + 1 %}
{% set total = pixels * cout %}
{% for row in range(nrows) %}
{% set start = row * 128 %}
{% set end = [start + 128, total]|min %}
{% if start < end %}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% set ns = namespace(pos=start, seg=0) %}
{% for j in range(4) %}
{% if ns.pos < end %}
{% set p = ns.pos // cout %}
{% set c = ns.pos % cout %}
{% set count = [end - ns.pos, 128 - c % 128, cout - c]|min if dw else [end - ns.pos, cout - c]|min %}
    SET LR6 LR9 ; SET LR5 CR0 ;;
{% set source = p * ob + (c // 128 if dw else c) %}
{% for i in range((source + 254) // 255) %}    INC LR6 {{[255, source - 255*i]|min}} ;;{% endfor %}
{% if dw %}
{% if c % 128 %}    INC LR5 {{c % 128}} ;;{% endif %}
    DEC LR5 1 ;;
{% endif %}
    LD.MULT R0 LR6 {{cr.tmpout}} ;;
{% if count > 1 %}
    {{number('LR11', count - 1)}}
pack_{{tag}}_{{row}}_{{j}}:
{% if dw %}
    MULT.EE LR5 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR7 {{cr.one_ds}}.L ; INC LR5 1 ; INC LR7 1 ; DEC LR11 1 ; BNE LR11 CR1 pack_{{tag}}_{{row}}_{{j}} ;;
{% else %}
    MULT.EE LR5 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR7 {{cr.one_ds}}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR11 1 ; LD.MULT R0 LR6 {{cr.tmpout}} ; BNE LR11 CR1 pack_{{tag}}_{{row}}_{{j}} ;;
{% endif %}
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR7 {{cr.one_ds}}.L {% if dw %}; INC LR5 1{% endif %} ; INC LR7 1 ;;
{% set ns.pos = ns.pos + count %}
{% endif %}
{% endfor %}
{% if act_out0 == 'sigmoid' and not dw %}
    SET LR11 {{cr.window_end}} ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE {{'relu' if act_out0 == 'sigmoid' and not dw else 'identity'}} {{ds if end - start == 128 else cr.data_sizes ~ '.H' if pixels == 1 else cr.tapstep ~ '.H'}} {{oq}} {{cr.out0}} LR4 ;;
    INC LR4 1 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.one_ds}}.H {{oq}} {{cr.out0}} LR4 ;;
    INC LR4 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}

{% macro stage(active, tag) %}
{% for d in range(stage_digits - 1) %}
    ACTIVATE.QUANTIZE identity {{active}} {{iq}} {{cr.tmpout}} LR1 ;;
    LD.MULT R0 LR1 {{cr.tmpout}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; INC LR1 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{active}} {{iq}} {{cr.tmpout}} LR1 ;;
{% if false %}
{% if short_sweep %}
    // Recover the spill residual directly, without loading a vector of -1s.
    ACTIVATE.QUANTIZE identity {{active}} {{tq}} {{cr.tmpout}} LR1 ;;
    LD.MULT R0 LR1 {{cr.tmpout}} ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{tq}} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{active}} {{tq}} {{cr.tmpout}} LR1 ;;
{% else %}
{% if dw %}
    ACTIVATE.QUANTIZE identity {{active}} {{tq}} {{cr.tmpout}} LR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% else %}
    SET LR11 CR0 ;;
    INC LR11 4 ; ACTIVATE.QUANTIZE identity {{active}} {{tq}} {{cr.tmpout}} LR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% endif %}
{% for d in range(stage_digits - 1) %}
    LD.MULT.CYCLIC LR1 {{cr.tmpout}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{tq}} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{active}} {{tq}} {{cr.tmpout}} LR1 ;;
{% endfor %}
{% endif %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR15 CR0 {% if dw %}; SET LR11 CR0{% endif %} ;;
    DEC LR15 1 {% if dw %}; INC LR11 4{% endif %} ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
{% if padding %}
    DEC LR5 {{padding}} ; DEC LR4 {{padding * ib}} ;;
{% for i in range((padding * ib * in0_d2 + 254) // 255) %}
    DEC LR4 {{[255, padding * ib * in0_d2 - 255*i]|min}} ;;
{% endfor %}
{% endif %}
row:
    SET LR6 CR0 ; SET LR8 LR4 {% if dw %}; SET LR7 LR5{% endif %} ;;
    {% if padding or (dw and kh > 1) %}
    {% if padding %}DEC LR6 {{padding}}{% endif %}{% if padding and dw and kh > 1 %} ; {% endif %}{% if dw and kh > 1 %}INC LR7 {{kh - 1}}{% endif %} ;;
    {% endif %}
{% if clip_y %}
    // Clip the vertical tap interval once for the entire output row.
    SET LR10 CR0 ; SET LR2 LR5 ; BLT.S LR7 {{cr.input_dims}}.L clip_top ;;
    SET LR7 {{cr.input_dims}}.L ;;
    DEC LR7 1 ;;
clip_top:
    BGE.S LR2 CR0 pixel ;;
    INC LR2 1 ; INC LR10 {{kw * 4}} ; ADD LR8 LR8 {{cr.pitch}}.L ; B clip_top ;;
{% endif %}
pixel:
{% if clip_y %}
    SET LR9 CR0 ;;
    INC LR9 5 ; LD.MULT R0 LR9 {{cr.weights}} ;;
{% else %}
    SET LR3 CR0 ; SET LR2 CR0 ;;
    INC LR2 5 ;;
block:
    SET LR9 LR2 ;;
    LD.MULT R0 LR9 {{cr.weights}} ;;
{% endif %}
{% for d in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    ; INC LR9 {{5 - digits if loop.last else 1}} {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
    {{'ADD LR12 LR8 LR3' if dw and not clip_y else 'SET LR12 LR8'}} ; SET LR13 {{'LR2' if clip_y else 'LR5'}} {% if clip_y %}; ADD LR9 LR9 LR10{% endif %} ;;
{% if center %}
    BLT.S LR6 CR0 ky ;;
    BGE.S LR6 {{cr.window_end}} ky ;;
center_y:
    SET LR15 LR12 ; LD.MULT R0 LR9 {{cr.weights}} ;;
    {{horizontal_window()}}
    B stage_pixel ;;
{% endif %}
ky:
{% if clip_y %}
    SET LR15 LR12 ; SET LR14 LR6 {% if bounded(0) == '0' %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% else %}
    BLT.S LR13 CR0 skip_y ; SET LR15 LR12 ;;
    BGE.S LR13 {{cr.input_dims}}.L skip_y ; SET LR14 LR6 ;;
{% if bounded(0) == '0' %}LD.MULT R0 LR9 {{cr.weights}} ;;{% endif %}
{% endif %}
{% if full_window %}
    BLT.S LR6 CR0 edge_x ;;
    BGE.S LR6 {{cr.window_end}}{{'.L' if out0_d3 == 14 else ''}} edge_x ; LD.MULT R0 LR9 {{cr.weights}} ;;
    {{horizontal_window()}}
edge_x:
{% endif %}
{% for x in range(kw) %}
    {{tap(x)}}
{% endfor %}
{% if not clip_y %}
    B next_y ;;
skip_y:
{% if dw %}
    INC LR9 {{4 * kw}} ;;
{% else %}
{% for x in range(kw) %}
    ADD LR9 LR9 {{cr.tapstep}}.L ;;
{% endfor %}
{% endif %}
next_y:
{% endif %}
{% if dw %}
    INC LR13 1 ; ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 ky ;;
{% else %}
    SET LR7 LR5 ; INC LR13 1 ;;
    INC LR7 {{kh}} ;;
    ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 ky ;;
{% endif %}
{% if center %}
stage_pixel:
{% endif %}
{% if ob > 1 %}
    SET LR14 CR0 ;;
    {{number('LR14', ob - 1)}}
    BGE.S LR3 LR14 tail ;;
    {{stage(ds if dw else cr.one_ds ~ '.L', 'direct_full')}}
    INC LR1 1 ; INC LR3 1 ; SET LR2 LR9 ; B block ;;
tail:
{% endif %}
    {{stage(cr.data_sizes ~ '.H' if dw else cr.one_ds ~ '.L', 'direct_tail')}}
{% if short_sweep %}
    INC LR1 1 ; INC LR6 {{stride}} ;;
    {{xstep('LR8', stride)}}
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
{% else %}
    INC LR1 1 ; INC LR6 {{stride}} ;;
    {{xstep('LR8', stride)}}
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
{% endif %}
    SET LR3 LR5 ; SET LR8 LR4 ; SET LR2 LR5 ;;
    B next_output_row ;;
    {% if padding %}INC LR2 {{padding}} ;;{% endif %}
    SET LR4 CR0 ; SET LR9 CR0 ;;
    {{number('LR10', ((out0_d3 + 1) // 2) * ((2 * cout + 127) // 128 + 1))}}
    BEQ LR2 CR0 pack_begin ;;
pack_y_offset:
    ADD LR4 LR4 LR10 ; DEC LR2 1 ; BNE LR2 CR1 pack_y_offset ;;
pack_begin:
{% if out0_d3 // 2 %}
    {{number('LR14', out0_d3 // 2)}}
pack_pairs:
    {{output_group('pair', 2)}}
{% for i in range((2 * ob + 254) // 255) %}
    INC LR9 {{[255, 2 * ob - 255 * i]|min}} ;;
{% endfor %}
    DEC LR14 1 ; BNE LR14 CR1 pack_pairs ;;
{% endif %}
{% if out0_d3 % 2 %}
    {{output_group('last', 1)}}
{% endif %}
next_output_row:
    SET LR5 LR3 ; SET LR4 LR8 ;;
    INC LR5 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
out_x:
    SET LR3 LR2 ; SET LR9 CR0 ;;
out_y:
    SET LR6 LR3 ; SET LR14 CR0 ;;
out_block:
{% if dw %}
    LD.MULT R0 LR6 {{cr.tmpout}} ;;
{% for d in range(stage_digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{cr.tmpout}}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{number('LR7', [128, cout]|min)}}
{% if cout > 128 %}
    {{number('LR11', cout // 128)}}
    BLT.S LR14 LR11 dense_count_ready ;;
    {{number('LR7', cout % 128 if cout % 128 else 128)}}
dense_count_ready:
    SET LR5 LR5 ;;
{% endif %}
    LD.MULT R0 LR6 {{cr.tmpout}} ;;
// Dense partials are scalar rows; gather them into the required channel lanes.
dense_lane:
{% for d in range(stage_digits) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.one_ds}}.L ; INC LR6 1 {% if loop.first %}; INC LR5 1{% endif %} ; LD.MULT R0 LR6 {{cr.tmpout}} {% if loop.last %}; DEC LR7 1 ; BNE LR7 CR1 dense_lane{% endif %} ;;
{% endfor %}
{% endif %}
    SET LR13 LR6 ;;
    {{activate('outer', ds)}}
    SET LR6 LR13 ;;
{% if cout % 128 %}
    {{number('LR7', (cout - 1) // 128)}}
    BEQ LR14 LR7 out_tail ;;
{% endif %}
    B out_store_vector ;;
{% if cout % 128 %}
out_tail:
    B out_store_vector ;;
{% endif %}
out_store_vector:
    SET LR7 LR3 ;;
{% for i in range(stage_digits) %}    ADD LR7 LR7 LR14 ;;{% endfor %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmpout}} LR7 ;;
out_stored:
    INC LR4 1 ; INC LR14 1 ;;
    {{number('LR7', (cout + 127) // 128)}}
    BLT.S LR14 LR7 out_block ;;
    {{number('LR7', stage_digits * ob * out0_d3)}}
    ADD LR3 LR3 LR7 ; INC LR9 1 ;;
    {{number('LR7', out0_d2)}}
    BLT.S LR9 LR7 out_y ;;
    {{number('LR7', stage_digits * ob)}}
    ADD LR2 LR2 LR7 ; INC LR8 1 ;;
    {{number('LR7', out0_d3)}}
    BLT.S LR8 LR7 out_x ;;
    B packed_output_begin ;;
{% macro packed_direct(tag, pixels) %}
{% for row in range((4 * cout + 127) // 128) %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% set ns = namespace(pos=row*128) %}
{% for j in range(8) %}
{% if ns.pos < [row*128+128, pixels*cout]|min %}
{% set p = ns.pos // cout %}
{% set c = ns.pos % cout %}
{% set count = [row*128+128-ns.pos, cout-c, 128-c%128]|min %}
    SET LR6 LR9 ; SET LR5 CR0 ;;
    {{number('LR11', p * stage_digits * ob * out0_d3 + (c//128) * stage_digits)}}
    ADD LR6 LR6 LR11 ;;
{% if c % 128 %}    INC LR5 {{c%128}} ;;{% endif %}
    DEC LR5 1 ;;
    {{number('LR11', count)}}
    LD.MULT R0 LR6 {{cr.tmpout}} ;;
direct_{{tag}}_{{row}}_{{j}}:
    MULT.EE LR5 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR7 {{cr.one_ds}}.L ; INC LR7 1 ; INC LR5 1 ; DEC LR11 1 ; BNE LR11 CR1 direct_{{tag}}_{{row}}_{{j}} ;;
{% set ns.pos = ns.pos + count %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ds if (row + 1)*128 <= pixels*cout else cr.window_end ~ '.H' if row*128 >= pixels*cout else cr.one_ds ~ '.H' if pixels == 4 else cr.tapstep ~ '.H'}} {{oq}} {{cr.out0}} LR4 ;;
    INC LR4 1 ;;
{% endfor %}
    {{number('LR11', pixels * stage_digits * ob * out0_d3)}}
    ADD LR9 LR9 LR11 ;;
{% endmacro %}
packed_output_begin:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
packed_direct_x:
    SET LR9 LR2 ;;
{% if out0_d2 // 4 %}
    {{number('LR14', out0_d2 // 4)}}
packed_direct_y:
    {{packed_direct('full', 4)}}
    DEC LR14 1 ; BNE LR14 CR1 packed_direct_y ;;
{% endif %}
{% if out0_d2 % 4 %}
    {{packed_direct('tail', out0_d2 % 4)}}
{% endif %}
    {{number('LR11', stage_digits * ob)}}
    ADD LR2 LR2 LR11 ; INC LR8 1 ;;
    {{number('LR11', out0_d3)}}
    BLT.S LR8 LR11 packed_direct_x ;;
    HALT ;;
{% if false %}
    SET LR4 CR0 ; SET LR9 CR0 ;;
{% macro pack_result(tag, pixels) %}
{% for row in range((4*cout+127)//128) %}
    SET LR7 CR0 ; DEC LR7 1 ;;
{% set ns = namespace(pos=row*128) %}
{% for j in range(8) %}
{% if ns.pos < [row*128+128, pixels*cout]|min %}
{% set p = ns.pos // cout %}
{% set c = ns.pos % cout %}
{% set count = [row*128+128-ns.pos, cout-c, 128-c%128]|min %}
    SET LR6 LR9 ; SET LR5 CR0 ;;
    {{number('LR11', p*((cout+127)//128)+c//128)}}
    ADD LR6 LR6 LR11 ;
    INC LR5 {{c%128}} ; DEC LR5 1 ; LD.MULT R0 LR6 {{cr.tmpout}} ;;
    {{number('LR11', count)}}
pack_new_{{tag}}_{{row}}_{{j}}:
    MULT.EE LR5 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR7 {{cr.one_ds}}.L ; INC LR5 1 ; INC LR7 1 ; DEC LR11 1 ; BNE LR11 CR1 pack_new_{{tag}}_{{row}}_{{j}} ;;
{% set ns.pos = ns.pos + count %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR4 ; INC LR4 1 ;;
{% endfor %}
    {{number('LR11', pixels*((cout+127)//128))}}
    ADD LR9 LR9 LR11 ;;
{% endmacro %}
    {{number('LR8', out0_d3)}}
pack_new_x:
{% if out0_d2 // 4 %}
    {{number('LR14', out0_d2 // 4)}}
pack_new_y:
    {{pack_result('full', 4)}}
    DEC LR14 1 ; BNE LR14 CR1 pack_new_y ;;
{% endif %}
{% if out0_d2 % 4 %}
    {{pack_result('tail', out0_d2 % 4)}}
{% endif %}
    DEC LR8 1 ; BNE LR8 CR1 pack_new_x ;;
    HALT ;;
{% endif %}
{% if false %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ;;
transpose_channel:
{% if out0_d3 == 14 %}
    SET LR6 LR3 ;;
{% if out0_d2 // 14 %}
    {{number('LR14', out0_d2 // 14)}}
linear_group_loop:
    {{linear_group('group', 14)}}
    DEC LR14 1 ;;
    BNE LR14 CR0 linear_group_loop ;;
{% endif %}
{% if out0_d2 % 14 %}
    {{linear_group('partial', out0_d2 % 14)}}
{% endif %}
{% else %}
    SET LR9 CR0 ; SET LR12 LR3 ;;
transpose_row:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% set op = 9 if out0_d3 == 14 else 1 %}
{% for slot in range(op) %}
    {{number('LR7', out0_d2)}}
    BGE.S LR9 LR7 transpose_store ; SET LR6 LR12 ;;
    {{number('LR7', out0_d3 - 1)}}
    LD.MULT R0 LR6 {{cr.tmpout}} ;;
{% if out0_d3 > 1 %}
transpose_y_{{slot}}:
{% for d in range(stage_digits) %}
{% if not loop.last %}
    MULT.EE {{'LR2' if dw else 'LR0'}} CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.one_ds}}.L {% if loop.first %}; INC LR5 1{% endif %} ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmpout}} ;;
{% else %}
    MULT.EE {{'LR2' if dw else 'LR0'}} CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR5 {{cr.one_ds}}.L ; ADD LR6 LR6 {{cr.pitch}}.H ; DEC LR7 1 ;;
{% endif %}
{% endfor %}
    LD.MULT R0 LR6 {{cr.tmpout}} ; BNE LR7 CR0 transpose_y_{{slot}} ;;
{% endif %}
{% for d in range(stage_digits) %}
    MULT.EE {{'LR2' if dw else 'LR0'}} CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.one_ds}}.L {% if loop.first %}; INC LR5 1{% endif %}{% if not loop.last %}; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmpout}}{% endif %} ;;
{% endfor %}
    INC LR9 1 ;;
    {{number('LR7', stage_digits * ob * out0_d3)}}
    ADD LR12 LR12 LR7 ;;
{% endfor %}
transpose_store:
    SET LR13 LR12 ;;
    {{activate('transpose', ds)}}
    SET LR12 LR13 ;;
{% if out0_d2 % op %}
    {{number('LR7', out0_d2)}}
    BEQ LR9 LR7 transpose_store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tapstep}}.H {{oq}} {{cr.out0}} LR4 ;;
{% if out0_d2 % op %}
    B transpose_stored ;;
transpose_store_tail:
    ACTIVATE.QUANTIZE identity {{cr.one_ds}}.H {{oq}} {{cr.out0}} LR4 ;;
transpose_stored:
{% endif %}
    INC LR4 1 ;;
{% if out0_d3 == 32 %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR4 ; INC LR4 1 ;;
{% endif %}
    {{number('LR7', out0_d2)}}
    BLT.S LR9 LR7 transpose_row ;;
{% endif %}
    INC LR8 1 ; INC LR2 1 ;;
{% if dw %}
    {{number('LR7', 128)}}
    BLT.S LR2 LR7 transpose_same_block ;;
    SET LR2 CR0 ; INC LR3 {{stage_digits}} ;;
transpose_same_block:
{% else %}
    INC LR3 {{stage_digits}} ;;
{% endif %}
    {{number('LR7', cout)}}
    BLT.S LR8 LR7 transpose_channel ;;
    HALT ;;
{% endif %}
{% if false %}
    # Gather preactivations into channel-local spatial rows before the LUT.
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; DEC LR4 1 ;;
channel_transpose:
    SET LR6 LR3 ;;
{% if out0_d2 >= 9 %}
    {{number('LR13', out0_d2 // 9)}}
group:
    {{packed_group('group', 9)}}
    DEC LR13 1 ;;
    BNE LR13 CR0 group ;;
{% endif %}
{% if out0_d2 % 9 %}
    {{packed_group('last', out0_d2 % 9)}}
{% endif %}
    INC LR2 1 ; INC LR8 1 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR2 LR7 same_block ;;
    SET LR2 CR0 ; INC LR3 {{stage_digits}} ;;
same_block:
    {{number('LR7', cout)}}
    BLT.S LR8 LR7 channel_transpose ;;
    HALT ;;
{% endif %}
{% if dw %}
{% for x in range(kw) %}
{% if bounded(x) == '1' %}
skip_x{{x}}:
    INC LR9 4 ; INC LR14 1
    {% if x + 1 < kw and bounded(x + 1) == '0' %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
    {{xstep('LR15')}}
    B next_x{{x}} ;;
{% endif %}
{% endfor %}
{% endif %}
