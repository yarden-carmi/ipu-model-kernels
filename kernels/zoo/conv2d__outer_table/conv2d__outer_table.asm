{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set digits = 4 if dw else 2 %}
{% set samples = 16 %}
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
    DEC LR5 {{padding}} ; DEC LR4 {{padding * ib}} ;;
{% for i in range(padding) %}
    SUB LR4 LR4 {{cr.pitch}}.L ;;
{% endfor %}
{% endif %}
row:
    SET LR6 CR0 ; SET LR8 LR4 ;;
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
{% if not dw %}next_y:{% endif %}
    SET LR7 LR5 ; INC LR13 1 ;;
    INC LR7 {{kh}} ;;
    ADD LR12 LR12 {{cr.pitch}}.L ; BLT.S LR13 LR7 ky ;;
{% if ob > 1 %}
    SET LR14 CR0 ;;
    INC LR14 {{ob - 1}} ;;
    BGE.S LR3 LR14 tail ;;
    {{activate('full', ds)}}
    ADD LR14 LR1 LR3 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.unpacked}} LR14 ; INC LR3 1 ; SET LR2 LR9 ; B block ;;
tail:
{% endif %}
    {{activate('tail', cr.pitch ~ '.H')}}
    ADD LR14 LR1 LR3 ;;
    ACTIVATE.QUANTIZE identity {{cr.pitch}}.H {{oq}} {{cr.unpacked}} LR14 ;;
    ADD LR1 LR1 {{cr.output_pixel_step}} ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
    ADD LR4 LR4 {{cr.pitch}}.L ;;
    {% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    INC LR5 {{stride}} ;;
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR11 CR0 ; DEC LR5 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
    {{count('LR12', out0_d3)}}
    {{count('LR13', out0_d3 * ob)}}
    {{count('LR14', out0_d2)}}
    {{count('LR15', 127)}}
pack_column:
    SET LR2 CR0 ; SET LR9 LR11 ;;
pack_group:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
{% for slot in range(4) %}
    SET LR3 LR2 ;;
{% if slot %}    INC LR3 {{slot}} ;;{% endif %}
{% for b in range(ob) %}
    SET LR8 CR0 ; SET LR7 CR0 ;;
    BGE.S LR3 LR14 pack_items_{{slot}}_{{b}} ;;
    LD.MULT R0 LR9 {{cr.unpacked}} ;;
pack_items_{{slot}}_{{b}}:
    BGE.S LR3 LR14 pack_zero_{{slot}}_{{b}} ;;
    MULT.EE LR8 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR6 {{cr.tapstep}}.H ; INC LR6 1 ;;
    B pack_accum_{{slot}}_{{b}} ;;
pack_zero_{{slot}}_{{b}}:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR6 {{cr.tapstep}}.H ; INC LR6 1 ;;
pack_accum_{{slot}}_{{b}}:
    BLT.S LR6 LR15 pack_partial_{{slot}}_{{b}} ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR5 ; INC LR5 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
pack_partial_{{slot}}_{{b}}:
    INC LR8 1 ; INC LR7 1 ;;
    {{count('LR10', [128, cout - b * 128]|min)}}
    BLT.S LR7 LR10 pack_items_{{slot}}_{{b}} ;;
    INC LR9 1 ;;
{% endfor %}
    SUB LR9 LR9 {{cr.output_pixel_step}} ;;
    ADD LR9 LR9 LR13 ;;
{% endfor %}
{% if (4 * cout) % 128 %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR5 ; INC LR5 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% endif %}
    INC LR2 4 ;;
    BLT.S LR2 LR14 pack_group ;;
    ADD LR11 LR11 {{cr.output_pixel_step}} ; INC LR1 1 ;;
    BLT.S LR1 LR12 pack_column ;;
{% if out0_d2 % 4 and ((out0_d2 % 4) * cout + 127) // 128 < (4 * cout + 127) // 128 %}
    # Entirely padded rows need inactive lanes, not an active quantized zero.
    SET LR1 CR0 ;;
    {{count('LR2', ((out0_d2 + 3) // 4 - 1) * ((4 * cout + 127) // 128) + ((out0_d2 % 4) * cout + 127) // 128)}}
    {{count('LR3', ((out0_d2 + 3) // 4) * ((4 * cout + 127) // 128))}}
    {{count('LR4', out0_d3)}}
zero_padding:
{% for r in range(((out0_d2 % 4) * cout + 127) // 128, (4 * cout + 127) // 128) %}
    SET LR5 LR2 ;;
{% if not loop.first %}    INC LR5 {{loop.index0}} ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.pack_zero}}.L {{oq}} {{cr.out0}} LR5 ;;
{% endfor %}
    ADD LR2 LR2 LR3 ; INC LR1 1 ;;
    BLT.S LR1 LR4 zero_padding ;;
{% endif %}
    HALT ;;
skip_y:
{% for x in range(kw) %}
    ADD LR9 LR9 {{cr.tapstep}}.L {% if loop.last %}; B {{'next_x' ~ (kw - 1) if dw else 'next_y'}}{% endif %} ;;
{% endfor %}
