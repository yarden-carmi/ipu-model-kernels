{% set ib = (in0_d1 + 127) // 128 %}
{% set pack = [1, 256 // out0_d3] | max %}
{% set parts = ([pack, out0_d2] | min * out0_d3 + 127) // 128 %}
{% set physical = (pack * out0_d3 + 127) // 128 %}
{% set mine = parts == 1 and ib == 4 and 2 <= out0_d3 <= 8 and in0_d3 == out0_d3 and padding == 1 and stride == 1 and kw == 3 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.store_ds ~ '.L' %}
{% macro step(reg, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
{% set plane = mine and kh == 3 and out0_d2 == in0_d2 and 2 <= out0_d2 <= 12 %}
{% if plane %}
{% macro plane_tap(ky,kx,dig) %}
{% set tag = ky ~ '_' ~ kx ~ '_' ~ dig %}
{% set y0 = 1 if ky == 0 else 0 %}
{% set y1 = out0_d2 - (1 if ky == 2 else 0) %}
{% set x0 = 1 if kx == 0 else 0 %}
{% set x1 = out0_d3 - (1 if kx == 2 else 0) %}
{% set gap = out0_d3 - x1 + x0 + 1 %}
{% set lane0 = y0 * out0_d3 + x0 - gap %}
{% set begin = ((y0+ky-1)*in0_d3+x0+kx-1)*ib %}
{% set stop = (y1-2)*out0_d3 + x1 - 2 %}
    SET LR15 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    {{step('LR11',lane0)}}
    {{step('LR12',stop)}}
pb_{{tag}}:
    SET LR9 LR15 ; SET LR10 LR11 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
    {% if begin %}INC LR9 {{begin}} ; {% endif %}INC LR8 1 ; LD.MULT R0 LR9 {{cr.in0}} ;;
{% macro span(final) %}
{% for x in range(x0,x1) %}
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR10 {{full}} ; INC LR10 {{gap if loop.first else 1}} {% if not (final and loop.last) %}; INC LR9 {{(gap if loop.last else 1)*ib}} ; LD.MULT R0 LR9 {{cr.in0}}{% endif %}{% if not final and loop.last %}; BLT.S LR10 LR12 py_{{tag}}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if y1-y0 > 1 %}
py_{{tag}}:
    {{span(false)}}
{% endif %}
    {{span(true)}}
    INC LR15 1 ; BLT.S LR15 {{cr.bounds}}.L pb_{{tag}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
plane_channel:
    LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ADD LR8 LR2 CR1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR8 1 ;;
{% for ky in range(3) %}{% for kx in range(3) %}
    {{plane_tap(ky,kx,0)}}
    {% if ky == 0 and kx == 0 %}{{plane_tap(ky,kx,1)}}{% endif %}
{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% if physical == 2 %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store_tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% endif %}
    INC LR2 {{2 + 10 * ib}} ; BLT.S LR2 {{cr.weight_last}} plane_channel ;;
    HALT ;;
{% else %}
{% macro tap(kx) %}
{% set lo = [0, (padding - kx + stride - 1) // stride] | max %}
{% set hi = [out0_d3 - 1, (in0_d3 - 1 + padding - kx) // stride] | min %}
{% if lo <= hi %}
{% if mine %}
{% set slots = ['LR0','LR4','LR7','LR15'] %}
    SET LR9 LR12 ; SET LR10 LR6 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR4 ;;
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR7 {% if not lo %}; DEC LR10 1{% endif %} ;;
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR15 {% if kx == 2 %}; INC LR9 4{% endif %} ;;
    LD.MULT R0 LR9 {{cr.in0}} ;;
{% macro pixel(last) %}
{% for slot in slots %}
    MULT.RC.VV {{slot}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR10 {{full}} {% if loop.first %}; INC LR10 1{% endif %}{% if last and loop.last %}; INC LR8 1 {% if kx < 2 %}; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0{% endif %}{% else %}; INC LR9 1 ; LD.MULT R0 LR9 {{cr.in0}}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% for x in range(lo, hi+1) %}{{pixel(loop.last)}}{% endfor %}
{% elif parts == 1 %}
{% set slots = ['LR0','LR4','LR7','LR15'] %}
{% set advance = 1 + (stride - 1) * ib %}
{% set start = (lo * stride + kx - padding) * ib %}
    SET LR10 LR6 ; SET LR11 LR6 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
{% for b in range(1,ib) %}
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} {{slots[b]}} {% if b == 1 and lo != 1 %}; {{ 'INC' if lo > 1 else 'DEC' }} LR10 {{ [1,lo-1] | max }}{% endif %}{% if b == 1 and hi %}; INC LR11 {{hi}}{% endif %}{% if b == 2 and start %}; {{ 'INC' if start > 0 else 'DEC' }} LR9 {{start | abs}}{% endif %} ;;
{% endfor %}
{% if ib == 1 %}{{step('LR10',lo-1)}}{{step('LR11',hi-1)}}{% endif %}
{% if ib <= 2 %}{{step('LR9',start)}}{% endif %}
x_{{kx}}:
{% for b in range(ib) %}
    LD.MULT R0 LR9 {{cr.in0}} ;;
    MULT.RC.VV {{slots[b]}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR10 {{full}} {% if loop.first %}; INC LR10 1 {% endif %}; INC LR9 {{ advance if loop.last else 1 }} {% if loop.last %}; BLT.S LR10 LR11 x_{{kx}} {% endif %};;
{% endfor %}
    INC LR8 1 ;;
{% else %}
    SET LR15 CR0 ; SET LR10 LR6 ; SET LR11 LR6 ;;
{% if lo %}INC LR10 {{lo}} ;;{% endif %}
{% if hi %}INC LR11 {{hi}} ;;{% endif %}
{% if parts == 2 %}
    BLT.S LR11 CR0 skip_{{kx}} ;;
    BGE.S LR10 LR7 skip_{{kx}} ;;
    BLT.S LR11 LR7 block_{{kx}} ;;
    SET LR11 LR7 ;;
    DEC LR11 1 ;;
{% endif %}
block_{{kx}}:
    SET LR9 LR12 ; SET LR10 LR6 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
    ADD LR9 LR9 LR15 ; INC LR8 1 {% if lo %}; INC LR10 {{lo}}{% endif %} ;;
    {{ step('LR9', (lo * stride + kx - padding) * ib) }}
{% if parts == 2 %}
    BGE.S LR10 CR0 aligned_{{kx}} ;;
align_{{kx}}:
    INC LR9 {{stride * ib}} ; INC LR10 1 ; BLT.S LR10 {{cr.bounds}}.H align_{{kx}} ;;
aligned_{{kx}}:
{% endif %}
    DEC LR10 1 ; DEC LR11 1 ;;
x_{{kx}}:
    LD.MULT R0 LR9 {{cr.in0}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR10 {{full}} ; INC LR9 {{stride * ib}} ; INC LR10 1 ; BLT.S LR10 LR11 x_{{kx}} ;;
    INC LR11 1 ; INC LR15 1 ; BLT.S LR15 {{cr.bounds}}.L block_{{kx}} ;;
    B next_{{kx}} ;;
skip_{{kx}}:
    INC LR8 {{ib}} ;;
next_{{kx}}:
{% endif %}
{% else %}
    INC LR8 {{ib}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if parts == 1 %}
    SET LR4 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    INC LR4 128 ; INC LR7 128 ; INC LR15 128 ;;
    INC LR7 128 ; INC LR15 128 ;;
    INC LR15 128 ;;
{% else %}
    SET LR7 CR0 ;;
    INC LR7 128 ;;
{% endif %}
channel:
    SET LR3 CR0 ; SET LR12 {{cr.input_start}} ; SET LR14 {{cr.packvals}}.L ;;
group:
{% if parts == 2 %}
    SET LR4 CR0 ;;
part:
{% endif %}
    LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ; SET LR5 LR3 ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; SET LR13 LR3 ; ADD LR8 LR2 CR1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
    {{ step('LR13', -padding) }}
{% if stride == 2 %}ADD LR13 LR13 LR3 ;;{% endif %}
{% if parts == 2 %}SUB LR6 LR6 LR4 ;;{% endif %}
y:
    ADD LR8 LR2 CR1 ; ADD LR3 LR13 {{cr.rewind}}.H ;;
    INC LR8 1 ;;
ky:
    BLT.S LR13 CR0 skip_y ;;
    BGE.S LR13 {{cr.heights}}.L skip_y {% if mine %}; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0{% endif %} ;;
{% for kx in range(kw) %}{{ tap(kx) }}{% endfor %}
{% if parts == 2 %}B next_y ;;{% endif %}
next_y:
    INC LR13 1 ; ADD LR12 LR12 {{cr.rowstep}}.L ; BLT.S LR13 LR3 ky ;;
    ADD LR12 LR12 {{cr.rewind}}.L {% if stride != kh %}; {{ 'INC' if stride > kh else 'DEC' }} LR13 {{ (stride-kh) | abs }}{% endif %} ;;
    INC LR6 {{out0_d3}} ; INC LR5 1 ; BLT.S LR5 LR14 y ;;
    BEQ LR14 {{cr.heights}}.H tail ;;
    {{ 'B full_second ;;' if parts == 2 else 'B full_first ;;' }}
tail:
{% if parts == 2 %}
    BNE LR4 CR0 tail_second ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; B stored ;;
{% if parts == 2 %}
tail_second:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store_tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; B stored ;;
full_second:
    BNE LR4 CR0 second ;;
{% endif %}
full_first:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store_ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; B stored ;;
{% if parts == 2 %}
second:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.rowstep}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
{% endif %}
stored:
    INC LR1 1 ;;
{% if parts == 1 and physical == 2 %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store_tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% endif %}
{% if parts == 2 %}
    BNE LR4 CR0 group_next ;;
    INC LR4 128 ;;
    {# Restore group origin for the second half. #}
    SET LR3 LR14 ;;
    BEQ LR14 {{cr.heights}}.H rewind_tail ;;
    DEC LR3 {{pack - 1}} ;;
    {{ step('LR12', -pack * stride * in0_d3 * ib) }}
    B part ;;
rewind_tail:
    {{ step('LR3', -((out0_d2 - 1) % pack)) }}
    {{ step('LR12', -((out0_d2 - 1) % pack + 1) * stride * in0_d3 * ib) }}
    B part ;;
group_next:
{% endif %}
    BEQ LR14 {{cr.heights}}.H channel_next ;;
    SET LR3 LR5 ; INC LR14 {{pack}} ;;
    BLT.S LR14 {{cr.heights}}.H group ;;
    SET LR14 {{cr.heights}}.H ; B group ;;
channel_next:
    INC LR2 {{2 + kh * kw * ib}} ; BLT.S LR2 {{cr.weight_last}} channel ;;
    HALT ;;
skip_y:
    INC LR8 {{kw * ib}} ; B next_y ;;
{% endif %}
