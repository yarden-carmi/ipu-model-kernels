{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set pack = [1, 128 // out0_d3] | max %}
{% set height = out0_d3 %}
{% set chunks = (height + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set ip = 1 %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set sq = cr.spatial_step ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set digits = 4 if dw else 2 %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set wide_sweep = dw and ob > 1 and stride == 1 and out0_d3 >= 14 %}
{% set samples = (16 if short_sweep else 64 if wide_sweep else 32) if act_out0 == 'hardswish' else 16 %}
{% if dw and stride == 1 and act_out0 == 'silu' %}{% set samples = 32 %}{% endif %}
{% set spatial_digits = 4 %}
{% set compact_stride = dw and stride == 2 and in0_d2 <= 32 %}
{% set tail_gate = act_out0 == 'silu' and not compact_stride %}
{% if act_out0 == 'silu' and not compact_stride %}{% set samples = 64 %}{% endif %}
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

{% macro gather_digits(last_pixel=false) %}
{% for d in range(spatial_digits) %}
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{sq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.tapstep}}.H
    {% if not loop.last %}; INC LR3 1 ; LD.MULT R0 LR3 {{cr.spatial}} {% if loop.first %}; INC LR5 1{% endif %}
    {% else %}; INC LR3 {{(ob - 1) * spatial_digits + 1}} ; DEC LR4 1
    {% if not last_pixel %}; LD.MULT R0 LR3 {{cr.spatial}}{% endif %}
    {% if height > 32 %}; BLT.S LR5 LR7 gather{% endif %}
    {% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro tap(x) %}
    BLT.S LR14 CR0 skip_x{{x}} ;;
    BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} {% if dw %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% if dw %}
{% if ip > 1 %}
    SET LR10 LR15 ; SET LR11 LR14 ; SET LR7 CR0 ;;
    INC LR7 {{ip}} ;;
divide_x{{x}}:
    BLT.S LR11 LR7 load_x{{x}} ;;
    INC LR10 1 ; DEC LR11 {{ip}} ; B divide_x{{x}} ;;
load_x{{x}}:
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    SET LR10 CR0 ;;
    BZ LR11 offset_ready{{x}} ;;
offset_x{{x}}:
    INC LR10 {{cin}} ; DEC LR11 1 ;;
    BNE LR11 CR0 offset_x{{x}} ;;
offset_ready{{x}}:
{% else %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
{% endif %}
{% for d in range(digits) %}
    MULT.RC.VV {{'LR10' if ip > 1 else 'LR0'}} R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% else %}; INC LR14 1 ; INC LR15 {{ib}} ; B next_x{{x}}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR11 LR15 ;;
{% for b in range(ib) %}
    {{products(x ~ '_' ~ b, [128, cin - b*128]|min)}}
{% endfor %}
    SET LR15 LR11 ;;
    B advance_x{{x}} ;;
{% endif %}
skip_x{{x}}:
    ADD LR9 LR9 {{cr.tapstep}}.L {% if dw %}; INC LR14 1 ; INC LR15 {{ib}}{% endif %} ;;
{% if not dw %}
advance_x{{x}}:
    INC LR14 1 ; INC LR15 {{ib}} ;;
{% else %}
next_x{{x}}:
{% endif %}
{% endmacro %}

{# Retain the seed's centered sub-bin LUT sweep. #}
{% macro activate(tag, active) %}
{% set mark = act_out0 == 'hardswish' and active != ds and height % 128 != 0 %}
{% set sample_active = ds if mark else active %}
{% if mark %}
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 6 ; INC LR12 127 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.EE LR12 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR12 {{cr.tapstep}}.H ;;
{% endif %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
{% if tail_gate %}
    INC LR11 5 ; INC LR10 {{samples + 1}} ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{active}} {{iq}} {{cr.samples}} LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; SET LR11 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
{% endif %}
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
    {% if tail_gate %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 3 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; DEC LR11 2 ; LD.MULT R0 LR11 {{cr.weights}}
    {% else %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
    {% endif %}
{% endif %}
        ; ACTIVATE.QUANTIZE generic {{sample_active}} {{oq}} {{cr.samples}} LR0 {% if not compact_stride %}; INC LR12 {{samples-2}}{% endif %} ;;
sample_{{tag}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{sample_active}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR12 sample_{{tag}} ;;
{% if compact_stride %}
    INC LR12 6 ;;
    LD.MULT R0 LR12 {{cr.samples}} ; SET LR10 CR0 ;;
    DEC LR12 6 ;;
{% else %}
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% endif %}
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
{% if compact_stride and in0_d2 > 16 %}
    SET LR11 LR12 ;;
    {% for i in range(4) %}DEC LR11 255 ;;{% endfor %}
    DEC LR11 4 ;;
sum_first_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR11 sum_first_{{tag}} ;;
    SET LR11 CR1 ; SET LR7 CR1 ;;
    INC LR11 1 ;;
{% endif %}
sum_{{tag}}:
    MULT.RC.VE LR0 {{'LR7' if compact_stride and in0_d2 > 16 else 'LR0'}} 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR12 sum_{{tag}} ;;
    MULT.RC.VE LR0 {{'LR7' if compact_stride and in0_d2 > 16 else 'LR0'}} 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% if tail_gate %}
    INC LR10 2 ; ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.samples}} LR0 ;;
    SET LR11 CR0 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    INC LR11 6 ; LD.MULT R0 LR11 {{cr.weights}} ; SET LR7 CR1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    MULT.EE LR7 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.samples}} LR10 ;;
    LD.MULT R0 LR10 {{cr.samples}} ;;
    LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.SUB.FIRST ;;
{% endif %}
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
    DEC LR5 {{padding}} {% if ip == 1 %}; DEC LR4 {{padding * ib}}{% endif %} ;;
{% for i in range(padding) %}
    SUB LR4 LR4 {{cr.pitch}}.L ;;
{% endfor %}
{% endif %}
row:
    SET LR6 CR0 ; SET LR8 LR4 ; SET LR1 CR0 ;;
    {% if padding %}DEC LR6 {{padding}} ;;{% endif %}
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
    {{'ADD LR12 LR8 LR3' if dw else 'SET LR12 LR8'}} ; SET LR13 LR5 ;;
ky:
    BLT.S LR13 CR0 skip_y ;;
    BGE.S LR13 {{cr.input_dims}}.L skip_y ;;
    SET LR15 LR12 ; SET LR14 LR6 ;;
{% for x in range(kw) %}
    {{tap(x)}}
{% endfor %}
    B next_y ;;
skip_y:
{% for x in range(kw) %}
    ADD LR9 LR9 {{cr.tapstep}}.L ;;
{% endfor %}
next_y:
    SET LR7 LR5 ; INC LR13 1 ;;
    INC LR7 {{kh}} ;;
    ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 ky ;;
{% if ob > 1 %}
    SET LR14 CR0 ;;
    INC LR14 {{ob - 1}} ;;
    BGE.S LR3 LR14 tail ;;
    {{spill(ds)}}
    INC LR1 1 ; INC LR3 1 ; SET LR2 LR9 ; B block ;;
tail:
{% endif %}
    {{spill(ds)}}
    INC LR1 1 ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
    // Regroup one output column at a time, keeping its input origin across the gather.
    SET LR13 LR4 ; SET LR15 LR5 ; SET LR1 CR0 ;;
    {% if padding %}INC LR5 {{padding}} ;;{% endif %}
    BZ LR5 output_origin ;;
output_offset:
    ADD LR1 LR1 {{cr.plane_pitch}} ; DEC LR5 {{stride}} ;;
    BNE LR5 CR0 output_offset ;;
output_origin:
    SET LR9 LR1 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ;;
    {{count('LR14', cout)}}
{% if height < 128 %}
packed_channels:
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR2 CR0 ;;
    DEC LR5 1 ; INC LR2 {{pack}} ;;
slot:
    SET LR3 LR8 ; LD.MULT R0 LR8 {{cr.spatial}} ; SET LR7 LR5 ;;
    INC LR7 {{height}} ;;
gather:
{% for d in range(spatial_digits) %}
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{sq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.tapstep}}.H
    {% if loop.first %}; INC LR5 1{% endif %}
    ; INC LR3 {{(ob - 1) * spatial_digits + 1 if loop.last else 1}} ; LD.MULT R0 LR3 {{cr.spatial}}
    {% if loop.last %}; BLT.S LR5 LR7 gather{% endif %} ;;
{% endfor %}
    INC LR6 1 ; DEC LR2 1 ; DEC LR14 1 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR6 LR7 packed_next_slot ;;
    SET LR6 CR0 ; INC LR8 {{spatial_digits}} ;;
packed_next_slot:
    BZ LR14 packed_write ;;
    BNE LR2 CR0 slot ;;
packed_write:
    {{activate('channels', cr.pitch ~ '.H')}}
{% if cout % pack %}
    BZ LR14 packed_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.pitch}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; BLT.S CR0 LR14 packed_channels ;;
{% if cout % pack %}
    B regrouped ;;
packed_tail:
    ACTIVATE.QUANTIZE identity {{cr.data_sizes}}.H {{oq}} {{cr.out0}} LR1 ;;
regrouped:
{% endif %}
{% else %}
plane:
    SET LR3 LR8 ;;
    {{count('LR4', height)}}
packed_row:
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR7 LR4 ; LD.MULT R0 LR3 {{cr.spatial}} ;;
{% if height >= 128 %}
    {{count('LR12', 128)}}
    BLT.S LR7 LR12 count_ready ;;
    SET LR7 LR12 ;;
count_ready:
{% endif %}
    DEC LR5 1 {% if height > 32 %}; DEC LR7 1{% endif %} ;;
{% if height <= 32 %}
{% for x in range(height) %}
    {{gather_digits(loop.last)}}
{% endfor %}
{% else %}
gather:
    {{gather_digits()}}
{% endif %}
{% if height >= 128 %}
    INC LR5 1 ;;
    BEQ LR5 LR12 full_row ;;
{% endif %}
    {{activate('packed', cr.pitch ~ '.H')}}
    ACTIVATE.QUANTIZE identity {{cr.pitch}}.H {{oq}} {{cr.out0}} LR1 ;;
{% if height >= 128 %}
    B row_written ;;
full_row:
    {{activate('full', ds)}}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
{% endif %}
row_written:
    INC LR1 1 ;;
    {% if height > 128 %}BNE LR4 CR0 packed_row ;;{% endif %}
    INC LR9 {{chunks}} ;;
    SET LR1 LR9 ;;
    INC LR2 1 ; INC LR6 1 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR6 LR12 next_plane ;;
    SET LR6 CR0 ; INC LR8 {{spatial_digits}} ;;
next_plane:
    BLT.S LR2 LR14 plane ;;
{% endif %}
    SET LR5 LR15 ; SET LR4 LR13 ;;
    ADD LR4 LR4 {{cr.pitch}}.L ;;
    {% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    INC LR5 {{stride}} ;;
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    HALT ;;
