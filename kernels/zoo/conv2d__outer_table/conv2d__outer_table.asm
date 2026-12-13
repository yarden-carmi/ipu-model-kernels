{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set tq = iq %}
{% set op = [1, 128 // out0_d3]|max - (1 if out0_d3 == 14 else 0) %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set samples = (8 if short_sweep else 128) if act_out0 == 'hardswish' else 16 %}
{# The pixel-major scratch mixes channels with different magnitudes. Carry
   residuals so that large values in one channel do not erase another. #}
{% set stage_digits = 2 if short_sweep else 6 if dw else 8 %}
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
    BLT.S LR14 CR0 skip_x{{x}} ;;
    BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} ; LD.MULT R0 LR9 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ; INC LR14 1 ;;
{% for d in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% else %}; INC LR15 {{ib}}{% endif %} ;;
{% endfor %}
next_x{{x}}:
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

{% macro gather_pixel() %}
{% for d in range(stage_digits) %}
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{tq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR5 {{cr.one_ds}}.L
    {% if loop.first %}; INC LR5 1{% endif %}
    {% if loop.last %}; ADD LR6 LR6 {{cr.y_step}}
    {% else %}; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmpout}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro gather(tag, count, active) %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
    DEC LR5 1 ; INC LR7 {{count - 1}} ;;
gather_{{tag}}:
    LD.MULT R0 LR6 {{cr.tmpout}} ;;
    {{gather_pixel()}}
    BLT.S LR5 LR7 gather_{{tag}} ;;
    {{activate(tag, active)}}
    ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.samples}} LR4 ; INC LR4 1 ;;
    SET LR11 CR0 ;;
    INC LR11 4 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% for d in range(3) %}
    LD.MULT.CYCLIC LR4 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.samples}} LR4 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}

{% macro packed_group(tag, width) %}
{% set pixels = width * out0_d3 %}
{% set full = pixels // 128 %}
{% set tail = pixels % 128 %}
{% if full %}
    {{number('LR14', full)}}
full_{{tag}}:
    {{gather(tag ~ '_full', 128, ds)}}
    DEC LR14 1 ;;
    BNE LR14 CR0 full_{{tag}} ;;
{% endif %}
{% if tail %}
    {{gather(tag ~ '_tail', tail, (cr.pitch if width == op else cr.tapstep) ~ '.H')}}
{% endif %}
{% endmacro %}

{% macro reorder(tag, count, active) %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{number('LR14', count)}}
reorder_channel_{{tag}}:
    {{number('LR9', out0_d3)}}
    SET LR2 LR11 ; SET LR7 CR0 ; LD.MULT R0 LR6 {{cr.samples}} ;;
    DEC LR2 1 ;;
reorder_x_{{tag}}:
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM.FIRST LR5 {{cr.one_ds}}.L ; INC LR2 1 ; INC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.samples}} ;;
{% for d in range(3) %}
    MULT.EE LR2 CR1 0 LR0 {{ds}} {{oq}} ; AGG.SUM LR5 {{cr.one_ds}}.L ; {{'DEC LR6 3' if loop.last else 'INC LR6 1'}} ; LD.MULT R0 LR6 {{cr.samples}} {% if loop.last %}; INC LR7 1{% endif %} ;;
{% endfor %}
    BLT.S LR7 LR9 reorder_x_{{tag}} ;;
    {{number('LR9', 4 * ((out0_d2 + op - 1) // op))}}
    ADD LR6 LR6 LR9 ; DEC LR14 1 ;;
    BNE LR14 CR0 reorder_channel_{{tag}} ;;
    ACTIVATE.QUANTIZE identity {{active}} {{oq}} {{cr.out0}} LR4 ; INC LR4 1 ;;
{% endmacro %}

{% macro stage(active) %}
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
pixel:
    SET LR3 CR0 ; SET LR2 CR0 ;;
    INC LR2 5 ;;
block:
    SET LR9 LR2 ;;
    LD.MULT R0 LR9 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
    {{'ADD LR12 LR8 LR3' if dw else 'SET LR12 LR8'}} ; SET LR13 LR5 ;;
ky:
    BLT.S LR13 CR0 skip_y ; SET LR15 LR12 ;;
    BGE.S LR13 {{cr.input_dims}}.L skip_y ; SET LR14 LR6 ;;
{% for x in range(kw) %}
    {{tap(x)}}
{% endfor %}
    B next_y ;;
{% if dw %}
{% for x in range(kw) %}
skip_x{{x}}:
    INC LR9 4 ; INC LR14 1 ; INC LR15 {{ib}} ; B next_x{{x}} ;;
{% endfor %}
{% endif %}
skip_y:
{% if dw %}
    INC LR9 {{4 * kw}} ;;
{% else %}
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
    {{stage(ds)}}
    INC LR1 1 ; INC LR3 1 ; SET LR2 LR9 ; B block ;;
tail:
{% endif %}
    {{stage(cr.data_sizes ~ '.H')}}
    INC LR1 1 ; INC LR6 {{stride}} ; INC LR8 {{stride * ib}} ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
    INC LR5 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    # Gather preactivations into channel-local spatial rows before the LUT.
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; INC LR4 127 ;;
channel_transpose:
    SET LR6 LR3 ;;
{% if out0_d2 >= op %}
    {{number('LR1', out0_d2 // op)}}
group:
    {{packed_group('group', op)}}
    DEC LR1 1 ;;
    BNE LR1 CR0 group ;;
{% endif %}
{% if out0_d2 % op %}
    {{packed_group('last', out0_d2 % op)}}
{% endif %}
    INC LR2 1 ; INC LR8 1 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR2 LR7 same_block ;;
    SET LR2 CR0 ; INC LR3 {{stage_digits}} ;;
same_block:
    {{number('LR7', cout)}}
    BLT.S LR8 LR7 channel_transpose ;;
    SET LR4 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    DEC LR4 1 ; INC LR10 128 ;;
reorder_ygroup:
    SET LR11 CR0 ;;
reorder_y:
    SET LR6 LR10 ;;
{% if cout // op %}
    {{number('LR13', cout // op)}}
reorder_full:
    {{reorder('full', op, cr.pitch ~ '.H')}}
    DEC LR13 1 ;;
    BNE LR13 CR0 reorder_full ;;
{% endif %}
{% if cout % op %}
    {{reorder('tail', cout % op, cr.one_ds ~ '.H')}}
{% endif %}
    {{number('LR9', out0_d3)}}
    ADD LR11 LR11 LR9 ; INC LR12 1 ;;
    {{number('LR9', out0_d2)}}
    BGE.S LR12 LR9 reorder_done ;;
    {{number('LR9', op * out0_d3)}}
    BLT.S LR11 LR9 reorder_y ;;
    INC LR10 4 ; B reorder_ygroup ;;
reorder_done:
    HALT ;;
