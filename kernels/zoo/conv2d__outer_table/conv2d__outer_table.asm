{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set tq = iq %}
{% set short_sweep = dw and ob == 1 and stride == 1 and out0_d3 >= 14 %}
{% set samples = (32 if stride == 1 and dw and in0_d3 > 7 else 8 if stride == 1 and dw else 64) if act_out0 == 'hardswish' else 16 %}
{# The pixel-major scratch mixes channels with different magnitudes. Carry
   residuals so that large values in one channel do not erase another. #}
{% set stage_digits = 4 if short_sweep else 6 if dw else 8 %}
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
    BLT.S LR14 CR0 skip_x{{x}} ;;
    BGE.S LR14 {{cr.input_dims}}.H skip_x{{x}} {% if dw %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% if dw %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
{% for d in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% else %}; INC LR14 1 ; ADD LR15 LR15 {{cr.pitch}}.L ; B next_x{{x}}{% endif %} ;;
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
    ADD LR9 LR9 {{cr.tapstep}}.L {% if dw %}; INC LR14 1 ; ADD LR15 LR15 {{cr.pitch}}.L{% endif %} ;;
{% if not dw %}
advance_x{{x}}:
    INC LR14 1 ; ADD LR15 LR15 {{cr.pitch}}.L ;;
{% else %}
next_x{{x}}:
{% endif %}
{% endmacro %}

{# Interior columns need no per-tap bounds checks. The last product
   preloads the next pixel, and the weight load is shared with its setup. #}
{% macro interior() %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
{% for x in range(kw) %}
    LD.MULT R0 LR9 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR9 1
    {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}
    {% elif x + 1 < kw %}; LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ; ADD LR15 LR15 {{cr.pitch}}.L
    {% else %}; B next_y{% endif %} ;;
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
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% else %}; SET LR13 LR5 ; {{'ADD LR12 LR8 LR3' if dw else 'SET LR12 LR8'}}{% endif %} ;;
{% endfor %}
ky:
    BLT.S LR13 CR0 skip_y ;;
    BGE.S LR13 {{cr.input_dims}}.L skip_y ;;
    SET LR15 LR12 ; SET LR14 LR6 ;;
{% if dw and kw >= 3 and in0_d3 > kw %}
    BLT.S LR6 CR0 checked_x ;;
    BLT.S LR6 {{cr.xstep}}.H interior_x ;;
checked_x:
{% endif %}
{% for x in range(kw) %}
    {{tap(x)}}
{% endfor %}
    B next_y ;;
{% if dw and kw >= 3 and in0_d3 > kw %}
interior_x:
    {{interior()}}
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
    INC LR13 1 ; INC LR12 {{ib}} ; BLT.S LR13 LR7 ky ;;
{% else %}
    SET LR7 LR5 ; INC LR13 1 ;;
    INC LR7 {{kh}} ;;
    INC LR12 {{ib}} ; BLT.S LR13 LR7 ky ;;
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
    INC LR1 1 ; INC LR6 {{stride}} ; ADD LR8 LR8 {{cr.xstep}}.L ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel ;;
    INC LR5 {{stride}} ; INC LR4 {{stride * ib}} ;;
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    # Gather preactivations into channel-local spatial rows before the LUT.
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; DEC LR4 1 ;;
    {{number('LR9', 128)}}
    {{number('LR1', cout)}}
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
    BLT.S LR2 LR9 same_block ;;
    SET LR2 CR0 ; INC LR3 {{stage_digits}} ;;
same_block:
    BLT.S LR8 LR1 channel_transpose ;;
    HALT ;;
