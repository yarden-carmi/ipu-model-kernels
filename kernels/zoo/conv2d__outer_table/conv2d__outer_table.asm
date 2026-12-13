{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set pack = 7 if 8 < out0_d2 <= 18 else 4 %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set sq = cr.spatial_step ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set digits = 4 %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set wide_sweep = dw and ob > 1 and stride == 1 and out0_d3 >= 14 %}
{% set samples = (16 if short_sweep else 64 if wide_sweep else 32) if act_out0 == 'hardswish' else 16 %}
{% set spatial_digits = 2 if wide_sweep else 4 %}
{% set compact_stride = stride == 2 and in0_d2 <= 32 %}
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

{% macro spill(active) %}
    // Preserve small preactivations beside large values until lanes are regrouped by channel.
    ACTIVATE.QUANTIZE identity {{active}} {{sq}} {{cr.spatial}} LR1 ;;
{% for digit in range(spatial_digits - 1) %}
    LD.MULT R0 LR1 {{cr.spatial}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.SUB ; INC LR1 1
        ; ACTIVATE.QUANTIZE identity {{active}} {{sq}} {{cr.spatial}} LR1 ;;
{% endfor %}
{% endmacro %}

{% macro gather_digits(next_row) %}
{% for d in range(spatial_digits) %}
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{sq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.tapstep}}.H
    {% if not loop.last %}; INC LR9 1 ; LD.MULT R0 LR9 {{cr.spatial}}
    {% elif next_row %}; ADD LR9 LR9 {{cr.spatial_step}}.L ; LD.MULT R0 LR9 {{cr.spatial}}{% endif %} ;;
{% endfor %}
    INC LR5 1 ;;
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
    {{spill(cr.data_sizes ~ '.H')}}
    INC LR1 1 ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
    INC LR5 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    BLT.S LR5 {{cr.output_dims}}.L row ;;

    // Gather a channel plane, packing columns with height on the lanes.
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ;;
{% if out0_d2 > 32 %}
{% for i in range((out0_d2 + 254) // 255) %}
    INC LR13 {{[255, out0_d2 - 255*i]|min}} ;;
{% endfor %}
{% endif %}
plane:
    SET LR3 LR8 ; SET LR4 CR0 ;;
{% if padding %}DEC LR4 {{padding}} ;;{% endif %}
group:
{% if out0_d2 > 32 %}
    SET LR14 LR1 ; SET LR7 CR0 ; SET LR5 CR0 ;;
{% for i in range(((pack * out0_d2 + 127) // 128 + 254) // 255) %}
    INC LR14 {{[255, (pack * out0_d2 + 127) // 128 - 255*i]|min}} ;;
{% endfor %}
{% else %}
    SET LR7 CR0 ; SET LR5 CR0 ;;
{% endif %}
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
column:
    SET LR9 LR3 ;;
{% if out0_d2 <= 32 %}
    LD.MULT R0 LR9 {{cr.spatial}} ;;
{% for y in range(out0_d2) %}
    {{ gather_digits(not loop.last) }}
{% endfor %}
{% else %}
    SET LR15 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
gather:
    LD.MULT R0 LR9 {{cr.spatial}} ;;
    {{gather_digits(false)}}
    ADD LR9 LR9 {{cr.spatial_step}}.L ; INC LR15 1 ;;
    BLT.S LR5 LR12 partial ;;
    {{activate('packed_full_row', ds)}}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR1 1 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
partial:
    BLT.S LR15 LR13 gather ;;
{% endif %}
    SET LR12 CR0 ;;
    INC LR12 {{pack}} ;;
    INC LR3 {{spatial_digits * ob}} ; INC LR4 {{stride}} ; INC LR7 1 ;;
    BGE.S LR4 {{cr.output_dims}}.H finish_group ;;
    BLT.S LR7 LR12 column ;;
finish_group:
{% if out0_d2 > 32 %}
    BGE.S LR1 LR14 group_written ;;
pad_group:
    BEQ LR5 CR0 pad_zero ;;
{% endif %}
{% if out0_d3 % pack %}
    BGE.S LR4 {{cr.output_dims}}.H pad_tail ;;
{% endif %}
    {{activate('packed', cr.pitch ~ '.H')}}
    ACTIVATE.QUANTIZE identity {{cr.pitch}}.H {{oq}} {{cr.out0}} LR1 ;;
{% if out0_d3 % pack %}
    B packed_written ;;
pad_tail:
    {{activate('packed_tail', cr.spatial_end ~ '.L')}}
    ACTIVATE.QUANTIZE identity {{cr.spatial_end}}.L {{oq}} {{cr.out0}} LR1 ;;
packed_written:
{% endif %}
{% if out0_d2 > 32 %}
    B pad_advance ;;
pad_zero:
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
pad_advance:
    SET LR5 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    BLT.S LR1 LR14 pad_group ;;
group_written:
{% else %}
    INC LR1 1 ;;
{% endif %}
    BLT.S LR4 {{cr.output_dims}}.H group ;;
    INC LR2 1 ; INC LR6 1 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR6 LR12 next_plane ;;
    SET LR6 CR0 ; INC LR8 {{spatial_digits}} ;;
next_plane:
    BLT.S LR2 {{cr.spatial_end}}.H plane ;;
    HALT ;;
