{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set pack = [1, 128 // out0_d3] | max %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set sq = cr.spatial_step ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set digits = 4 %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set wide_sweep = dw and ob > 1 and stride == 1 and out0_d3 >= 14 %}
{% set clip_y = wide_sweep and padding < kh and out0_d2 - 1 - padding < in0_d2 %}
{% set samples = (16 if short_sweep else 64 if wide_sweep else 32) if act_out0 == 'hardswish' else 16 %}
{# Two wide-exponent digits preserve the unit-stride wide depthwise results
   through the transpose, without shortening the activation sweep. #}
{% set spatial_digits = 2 if wide_sweep else 3 if dw else 4 %}
{% set compact_stride = dw and stride == 2 and in0_d2 <= 32 %}
{% if compact_stride %}{% set samples = 2048 %}{% endif %}
{% macro products(tag, n) %}
    LD.MULT R0 LR15 {{cr.in0}} ; SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; INC LR10 {{n - 1}} ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; INC LR15 1 ;;
reduce_{{tag}}:
{% for d in range(digits) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; INC LR9 1
    {% if loop.first %}; INC LR7 1{% endif %}
    {% if loop.last %}; BLT.S LR7 LR10 reduce_{{tag}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro count(reg, n) %}
    {% if n <= 255 %}
    SET {{reg}} CR0 ;;
    {% if n %}INC {{reg}} {{n}} ;;{% endif %}
    {% else %}
    SET {{reg}} CR0 ;;
{% for bit in range(n.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
{% endfor %}
    {% endif %}
{% endmacro %}

{% macro spill(active) %}
    // Preserve small preactivations beside large values until lanes are regrouped by channel.
    ACTIVATE.QUANTIZE identity {{active}} {{sq}} {{cr.spatial}} LR1 ;;
{% for digit in range(spatial_digits - 1) %}
    LD.MULT R0 LR1 {{cr.spatial}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.SUB ; INC LR1 1
        ; ACTIVATE.QUANTIZE identity {{active}} {{sq}} {{cr.spatial}} LR1 ;;
{% endfor %}
{% endmacro %}

{% macro gather_digits() %}
{% for d in range(spatial_digits) %}
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{sq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.tapstep}}.H
    {% if not loop.last %}; INC LR3 1 ; LD.MULT R0 LR3 {{cr.spatial}} {% if loop.first %}; INC LR5 1{% endif %}
    {% else %}; INC LR3 {{(ob - 1) * spatial_digits + 1}} ; DEC LR4 1
    ; LD.MULT R0 LR3 {{cr.spatial}} ; BLT.S LR5 LR7 gather
    {% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro bounds(x) %}{{ 1 if x < padding or (out0_d3 - 1) * stride + x - padding >= in0_d3 else 0 }}{% endmacro %}
{% macro tap(x) %}
{% set left = x < padding %}
{% set right = (out0_d3 - 1) * stride + x - padding >= in0_d3 %}
{% if dw %}
    {% if left %}BLT.S LR14 CR0 skip_x{{x}} {% if not right %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;{% endif %}
    {% if right %}BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} ; LD.MULT R0 LR9 {{cr.weights}} ;;{% endif %}
{% else %}
    BLT.S LR14 CR0 skip_x{{x}} ;;
    BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} ;;
{% endif %}
{% if dw %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
{% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% else %}; INC LR14 1 ; INC LR15 {{ib}}{% if x + 1 < kw and bounds(x + 1) == '0' %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %}{% endif %} ;;
{% endfor %}
{% if x + 1 < kw and bounds(x) == '1' %}next_x{{x}}:{% endif %}
{% else %}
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

{# Retain the seed's centered sub-bin LUT sweep. #}
{% macro activate(tag, active) %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
{% if compact_stride %}
    // Save the negative-tail gate separately; the narrower LUT cannot represent that tail.
    SET LR12 CR1 ;;
{% for bit in range(samples.bit_length() - 1) %}    ADD LR12 LR12 LR12 ;;
{% endfor %}
    SET LR10 LR12 ; INC LR11 5 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{active}} {{oq}} {{cr.samples}} LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; SET LR11 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    DEC LR12 2 ; SET LR10 CR0 ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% if compact_stride %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 3 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; DEC LR11 2 ; LD.MULT R0 LR11 {{cr.weights}}
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
{% endif %}
        ; ACTIVATE.QUANTIZE generic {{active}} {{oq}} {{cr.samples}} LR0 {% if not compact_stride %}; INC LR12 {{samples-2}}{% endif %} ;;
sample_{{tag}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{active}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR12 sample_{{tag}} ;;
{% if compact_stride %}
    INC LR12 6 ;;
    LD.MULT R0 LR12 {{cr.samples}} ; SET LR10 CR0 ;;
    DEC LR12 6 ;;
{% else %}
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% endif %}
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR12 sum_{{tag}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% if compact_stride %}
    SET LR10 LR12 ; INC LR11 4 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    INC LR10 3 ; ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.samples}} LR10 ;;
    DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{active}} {{oq}} {{cr.samples}} LR10 ;;
    LD.MULT R0 LR10 {{cr.samples}} ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
{% endif %}
{% endmacro %}

{% macro zero_rows(n, tag) %}
{% if n <= 8 %}
{% for i in range(n) %}
    ACTIVATE.QUANTIZE identity {{cr.data_sizes}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
{% else %}
    {{count('LR14', n)}}
zero_{{tag}}:
    ACTIVATE.QUANTIZE identity {{cr.data_sizes}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; DEC LR14 1 ;;
    BLT.S CR0 LR14 zero_{{tag}} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
{% if compact_stride %}
    {{count('LR10', samples + 4)}}
    {{count('LR11', 3)}}
    LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST
        ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.samples}} LR10 ;;
{% endif %}
{% if padding %}
    DEC LR5 {{padding}} ; DEC LR4 {{padding * ib}} ;;
{% for i in range(padding) %}
    SUB LR4 LR4 {{cr.pitch}}.L ;;
{% endfor %}
{% endif %}
row:
    SET LR6 CR0 ; SET LR8 LR4 {% if dw %}; SET LR7 LR5{% endif %} ;;
    {% if padding %}DEC LR6 {{padding}} {% if dw and kh > 1 %}; INC LR7 {{kh - 1}}{% endif %} ;;
    {% elif dw and kh > 1 %}INC LR7 {{kh - 1}} ;;{% endif %}
{% if clip_y %}
    // All pixels and channel blocks in this row share the same valid ky interval.
    SET LR10 CR0 ; SET LR11 LR5 ; BLT.S LR7 {{cr.input_dims}}.L clip_top ;;
    SET LR7 {{cr.input_dims}}.L ;;
    DEC LR7 1 ;;
clip_top:
    BGE.S LR11 CR0 pixel ;;
    INC LR11 1 ; INC LR10 {{kw * digits}} ; ADD LR8 LR8 {{cr.pitch}}.L ; B clip_top ;;
{% endif %}
pixel:
    SET LR3 CR0 ; SET LR2 CR0 ;;
    INC LR2 7 ;;
block:
    SET LR9 LR2 ;;
    LD.MULT R0 LR9 {{cr.weights}} ;;
{% for d in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
    {{'ADD LR12 LR8 LR3' if dw else 'SET LR12 LR8'}} ; SET LR13 {{'LR11' if clip_y else 'LR5'}} {% if clip_y %}; ADD LR9 LR9 LR10{% endif %} ;;
ky:
{% if clip_y %}
    SET LR15 LR12 ; SET LR14 LR6 {% if bounds(0) == '0' %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% elif dw %}
    BLT.S LR13 CR0 skip_y ; SET LR15 LR12 ;;
    BGE.S LR13 {{cr.input_dims}}.L skip_y ; SET LR14 LR6 {% if bounds(0) == '0' %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% else %}
    BLT.S LR13 CR0 skip_y ;;
    BGE.S LR13 {{cr.input_dims}}.L skip_y ;;
    SET LR15 LR12 ; SET LR14 LR6 ;;
{% endif %}
{% for x in range(kw) %}
    {{tap(x)}}
{% endfor %}
{% if not dw %}
    B next_y ;;
skip_y:
{% for x in range(kw) %}
    ADD LR9 LR9 {{cr.tapstep}}.L ;;
{% endfor %}
{% endif %}
next_y:
{% if dw %}
    INC LR13 1 ; ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 ky ;;
{% else %}
    SET LR7 LR5 ; INC LR13 1 ;;
    INC LR7 {{kh}} ;;
    ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 ky ;;
{% endif %}
{% if ob > 1 %}
    SET LR14 CR0 ;;
    INC LR14 {{ob - 1}} ;;
    BGE.S LR3 LR14 tail ;;
    {{spill(ds)}}
    INC LR1 1 ; INC LR3 1 ; {% if clip_y %}INC LR2 {{(1 + kh * kw) * digits}}{% else %}SET LR2 LR9{% endif %} ; B block ;;
tail:
{% endif %}
    {{spill(ds)}}
    INC LR1 1 ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
    INC LR5 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    BLT.S LR5 {{cr.output_dims}}.L row ;;

    // Gather consecutive pixels, restarting at the first pixel for each channel.
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ;;
plane:
    SET LR3 LR8 ;;
    {{count('LR14', (out0_d2 + pack - 1) // pack)}}
group:
    {{count('LR4', pack * out0_d3)}}
{% if out0_d2 % pack %}
    BNE LR14 CR1 packed_row ;;
    {{count('LR4', (out0_d2 % pack) * out0_d3)}}
{% endif %}
packed_row:
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR7 LR4 ; LD.MULT R0 LR3 {{cr.spatial}} ;;
{% if pack * out0_d3 >= 128 %}
    {{count('LR12', 128)}}
    BLT.S LR7 LR12 count_ready ;;
    SET LR7 LR12 ;;
count_ready:
{% endif %}
    DEC LR7 1 ; DEC LR5 1 ;;
gather:
    {{gather_digits()}}
{% if pack * out0_d3 >= 128 %}
    INC LR5 1 ;;
    BEQ LR5 LR12 full_row ;;
{% endif %}
{% if out0_d2 % pack and out0_d2 > pack %}
    BEQ LR14 CR1 tail_row ;;
    {{activate('packed', cr.pitch ~ '.H')}}
    ACTIVATE.QUANTIZE identity {{cr.pitch}}.H {{oq}} {{cr.out0}} LR1 ;;
    B row_written ;;
tail_row:
{% endif %}
{% if out0_d2 % pack %}
    {{activate('tail', cr.spatial_end ~ '.L')}}
    ACTIVATE.QUANTIZE identity {{cr.spatial_end}}.L {{oq}} {{cr.out0}} LR1 ;;
{% else %}
    {{activate('packed', cr.pitch ~ '.H')}}
    ACTIVATE.QUANTIZE identity {{cr.pitch}}.H {{oq}} {{cr.out0}} LR1 ;;
{% endif %}
{% if pack * out0_d3 >= 128 %}
    B row_written ;;
full_row:
    {{activate('full', ds)}}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
{% endif %}
row_written:
    INC LR1 1 ;;
    BNE LR4 CR0 packed_row ;;
    DEC LR14 1 ;;
    BNE LR14 CR0 group ;;
plane_tail:
{% set tail_rows = (((out0_d2 - 1) % pack + 1) * out0_d3 + 127) // 128 %}
{% set group_rows = (pack * out0_d3 + 127) // 128 %}
    {{zero_rows(group_rows - tail_rows, 'tail')}}
    INC LR2 1 ; INC LR6 1 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR6 LR12 next_plane ;;
    SET LR6 CR0 ; INC LR8 {{spatial_digits}} ;;
next_plane:
    BLT.S LR2 {{cr.spatial_end}}.H plane ;;
    HALT ;;
{% if dw %}
    // Keep padding exits out of the hot, in-bounds stencil path.
{% if not clip_y %}
skip_y:
    INC LR9 {{kw * digits}} ; B next_y ;;
{% endif %}
{% for x in range(kw) %}
{% if bounds(x) == '1' %}
skip_x{{x}}:
    INC LR9 {{digits}} ; INC LR14 1 ; INC LR15 {{ib}} {% if x + 1 < kw and bounds(x + 1) == '0' %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ; B {{'next_y' if loop.last else 'next_x' ~ x}} ;;
{% endif %}
{% endfor %}
{% endif %}
