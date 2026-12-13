{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set pack = 2 %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set sq = cr.spatial_step ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set digits = 4 %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set wide_sweep = dw and ob > 1 and stride == 1 and out0_d3 >= 14 %}
{% set samples = (64 if wide_sweep else 16 if short_sweep else 32) if act_out0 == 'hardswish' else 16 %}
{% set spatial_digits = 2 if wide_sweep else 4 %}
{% set compact_stride = stride == 2 and in0_d2 <= 32 %}
{% if compact_stride %}{% set samples = 256 %}{% endif %}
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
    {% if not loop.last %}
      {% if loop.first and pack * out0_d3 <= 128 %}; INC LR5 1 ; ADD LR9 LR3 CR1
      {% else %}; INC LR9 1{% endif %}
      ; LD.MULT R0 LR9 {{cr.spatial}}
    {% else %}; INC LR3 {{spatial_digits * ob}} ; DEC LR7 1
      {% if pack * out0_d3 > 128 %}; DEC LR4 1
       {% else %}; LD.MULT R0 LR3 {{cr.spatial}} ; BNE LR7 CR0 gather{% endif %}
    {% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro tap(x) %}
    BLT.S LR14 CR0 skip_x{{x}} ;;
    BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} {% if dw %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% if dw %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
{% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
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
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
{% if compact_stride %}
    // Save the negative-tail gate separately; the narrower LUT cannot represent that tail.
    SET LR12 CR1 ;;
{% for bit in range(samples.bit_length() - 1) %}    ADD LR12 LR12 LR12 ;;
{% endfor %}
    SET LR10 LR12 ; INC LR11 5 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{active}} {{iq}} {{cr.samples}} LR10 ;;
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
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR12 sum_{{tag}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% if tag == 'tail' and dw and act_out0 == 'hardswish' and not compact_stride %}
    // Keep signed zero in a short all-negative output row without accumulating
    // the implicit leading bits decoded from all-zero LUT sample rows.
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ;;
{% endif %}
{% if compact_stride %}
    SET LR10 LR12 ; INC LR11 3 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    INC LR10 3 ; ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.samples}} LR10 ;;
    DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{active}} {{oq}} {{cr.samples}} LR10 ;;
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
{% if padding %}
    DEC LR5 {{padding}} ; DEC LR4 {{padding * ib}} ;;
{% for i in range(padding) %}
    SUB LR4 LR4 {{cr.pitch}}.L ;;
{% endfor %}
{% endif %}
row:
    SET LR6 CR0 ; SET LR8 LR4 {% if short_sweep %}; SET LR7 LR5{% endif %} ;;
    {% if padding %}DEC LR6 {{padding}} {% if short_sweep and kh > 1 %}; INC LR7 {{kh - 1}}{% endif %} ;;
    {% elif short_sweep and kh > 1 %}INC LR7 {{kh - 1}} ;;{% endif %}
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
{% if short_sweep %}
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
    INC LR1 1 ; INC LR3 1 ; SET LR2 LR9 ; B block ;;
tail:
{% endif %}
    {{spill(ds)}}
    INC LR1 1 ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
    INC LR5 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    BLT.S LR5 {{cr.output_dims}}.L row ;;

    // Gather consecutive pixels of one channel into each packed row group.
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
plane:
    SET LR3 LR8 ;;
    {{count('LR4', out0_d2 * out0_d3)}}
group:
    {{count('LR7', pack * out0_d3)}}
{% if pack * out0_d3 <= 128 %}
    // Clamp once per packed group, so the gather needs only one loop bound.
    BLT.S LR7 LR4 packed_row ;;
    SET LR7 LR4 ;;
{% endif %}
packed_row:
{% if pack * out0_d3 <= 128 %}
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SUB LR4 LR4 LR7 ;;
    DEC LR5 1 ; DEC LR7 1 ; LD.MULT R0 LR3 {{cr.spatial}} ;;
gather:
    // The last digit preloads the next pixel's first digit. A guard scratch
    // row makes that load safe on the last pixel of the last channel block.
    {{gather_digits()}}
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; SET LR5 CR0 ;;
gather:
    SET LR9 LR3 ; LD.MULT R0 LR3 {{cr.spatial}} ;;
    {{gather_digits()}}
    INC LR5 1 ; BEQ LR4 CR0 finish_row ;;
    BEQ LR7 CR0 finish_row ;;
    BLT.S LR5 LR13 gather ;;
{% endif %}
finish_row:
{% if pack * out0_d3 > 128 %}
    BEQ LR5 LR13 full_row ;;
{% endif %}
{% if out0_d2 % pack and out0_d2 > pack %}
    BEQ LR4 CR0 tail_row ;;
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
{% if pack * out0_d3 > 128 %}
    B row_written ;;
full_row:
    {{activate('full', ds)}}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
{% endif %}
row_written:
    INC LR1 1 ;;
    BEQ LR4 CR0 plane_tail ;;
{% if pack * out0_d3 > 128 %}
    BNE LR7 CR0 packed_row ;;
{% endif %}
    B group ;;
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
