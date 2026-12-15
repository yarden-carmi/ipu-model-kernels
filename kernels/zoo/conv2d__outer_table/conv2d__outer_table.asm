{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set tq = iq %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set full_window = dw and in0_d3 >= kw and not short_sweep %}
{% set clip_y = false %}
{% set center = clip_y and in0_d3 >= kw and padding > 0 %}
{% set digits = 3 if short_sweep else 4 %}
{% macro bounded(x) %}{{ '0' if short_sweep and x >= padding and out0_d3 - 1 + x - padding < in0_d3 else '1' }}{% endmacro %}
{% set samples = (8 if short_sweep else 64) if act_out0 == 'hardswish' else 16 %}
{# The pixel-major scratch mixes channels with different magnitudes. Carry
   residuals so that large values in one channel do not erase another. #}
{% set stage_digits = 6 if dw else 4 %}
{% macro products(tag, n) %}
    LD.MULT R0 LR15 {{cr.in0}} ; SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; INC LR10 {{n - 1}} ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; INC LR15 1 ;;
reduce_{{tag}}:
{% for d in range(4) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; INC LR9 1
    {% if loop.first %}; INC LR7 1{% endif %}
    {% if loop.last %}; BLT.S LR7 LR10 reduce_{{tag}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro number(reg, n) %}
    SET {{reg}} CR0 ;;
{% for i in range((n + 254) // 255) %}
    INC {{reg}} {{[255, n - 255*i]|min}} ;;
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
    {% if loop.last %}; INC LR15 {{ib}}{% endif %} ;;
{% endfor %}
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
    INC LR14 1 ; INC LR15 {{ib}} ;;
{% endif %}
{% endmacro %}

{# A complete horizontal window needs no per-tap coordinate checks.
   Advance the input pointer alongside the last digit of each tap. #}
{% macro horizontal_window() %}
{% if not center %}
    LD.MULT R0 LR9 {{cr.weights}} ;;
{% endif %}
{% for x in range(kw) %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
{% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    {% if x != kw - 1 or not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %}
    ; INC LR9 {{5 - digits if loop.last else 1}} {% if loop.last and x != kw - 1 %}; INC LR15 {{ib}}{% endif %}
    {% if loop.last and x == kw - 1 %}
    {% if center %}; INC LR13 1 ; ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 center_y
    {% else %}; B next_y{% endif %}
    {% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}

{# Retain the seed's centered sub-bin LUT sweep. #}
{% macro activate(tag, active) %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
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
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{tq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.one_ds}}.L
    {% if loop.first %}; INC LR5 1{% endif %}
    {% if loop.last %}; INC LR6 {{stage_digits * (ob - 1) + 1}}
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

{% macro stage(active) %}
    ACTIVATE.QUANTIZE identity {{active}} {{iq}} {{cr.tmpout}} LR1 ;;
{% for i in range(stage_digits - 1) %}
    LD.MULT R0 LR1 {{cr.tmpout}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; INC LR1 1
    ; ACTIVATE.QUANTIZE identity {{active}} {{iq}} {{cr.tmpout}} LR1 ;;
{% endfor %}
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
{% for i in range(padding) %}
    SUB LR4 LR4 {{cr.pitch}}.L ;;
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
    BGE.S LR6 {{cr.window_end}} edge_x ;;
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
    INC LR14 {{ob - 1}} ;;
    BGE.S LR3 LR14 tail ;;
    {{stage(ds)}}
    INC LR1 1 ; INC LR3 1 ; SET LR2 LR9 ; B block ;;
tail:
{% endif %}
    {{stage(cr.data_sizes ~ '.H')}}
{% if short_sweep %}
    INC LR1 1 ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
{% else %}
    INC LR1 1 ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
{% endif %}
    INC LR5 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    B transpose_begin ;;
    # Gather preactivations into channel-local spatial rows before the LUT.
transpose_begin:
{% if out0_d2 <= 128 %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; DEC LR4 1 ;;
    {{number('LR15', out0_d3 * ob * stage_digits - stage_digits + 1)}}
transpose_channel:
    SET LR11 LR3 ;;
{% set pack = [1, 128 // out0_d2] | max %}
{% macro transpose_group(tag, count, active) %}
    SET LR5 CR0 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ; INC LR9 {{count - 1}} ;;
transpose_x_{{tag}}:
    SET LR6 LR11 ; SET LR14 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{out0_d2 - 1}} ; LD.MULT R0 LR6 {{cr.tmpout}} ;;
transpose_y_{{tag}}:
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM.FIRST LR5 {{cr.one_ds}}.L
    ; INC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmpout}} ;;
{% for d in range(stage_digits - 1) %}
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR5 {{cr.one_ds}}.L
    {% if loop.last %}; INC LR14 1 ; ADD LR6 LR6 LR15
    ; LD.MULT R0 LR6 {{cr.tmpout}} ; BLT.S LR14 LR7 transpose_y_{{tag}}
    {% else %}; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmpout}}{% endif %} ;;
{% endfor %}
    INC LR11 {{ob * stage_digits}} ; INC LR13 1 ; BLT.S LR13 LR9 transpose_x_{{tag}} ;;
    SET LR1 LR11 ; SET LR14 LR10 ;;
    {{activate('trans_' ~ tag, active)}}
    SET LR11 LR1 ; SET LR10 LR14 ;;
    ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.out0}} LR4 ; INC LR4 1 ;;
{% endmacro %}
{% if out0_d3 // pack %}
    {{number('LR10', out0_d3 // pack)}}
transpose_group_loop:
    {{transpose_group('full', pack, cr.pitch ~ '.H')}}
    DEC LR10 1 ;;
    BNE LR10 CR0 transpose_group_loop ;;
{% endif %}
{% if out0_d3 % pack %}
    {{transpose_group('tail', out0_d3 % pack, cr.tapstep ~ '.H')}}
{% endif %}
    INC LR2 1 ; INC LR8 1 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR2 LR7 transpose_same_block ;;
    SET LR2 CR0 ; INC LR3 {{stage_digits}} ;;
transpose_same_block:
    {{number('LR7', cout)}}
    BLT.S LR8 LR7 transpose_channel ;;
    HALT ;;
{% endif %}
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
{% if dw %}
{% for x in range(kw) %}
{% if bounded(x) == '1' %}
skip_x{{x}}:
    INC LR9 4 ; INC LR14 1 ; INC LR15 {{ib}}
    {% if x + 1 < kw and bounded(x + 1) == '0' %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ; B next_x{{x}} ;;
{% endif %}
{% endfor %}
{% endif %}
