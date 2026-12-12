{% set ip = 9 if in0_d3 == 14 else 1 %}
{% set split = false %}
{% set op = 4 if out0_d3 == 14 else 1 %}
{% set pack32 = stride == 2 and out0_d3 == 32 %}
{% set ix = (in0_d3 * ip + 127) // 128 %}
{% set q = cr.input_formats ~ '.L' %}
{% set oq = cr.output_formats ~ '.L' %}
{% set aq = cr.output_formats ~ '.H' if stride == 2 and ip > 1 and not split else oq %}
{% set ds = cr.full_ds ~ '.L' %}
{% set wide = not pack32 and stride == 2 and ix == 2 and kw - padding <= 4 and out0_d3 <= 128 and op == 1 %}
{% set vector = not pack32 and (wide or (ip == 1 and op == 1 and ix == 1 and stride == 1 and kw - padding <= 4)) %}
{% set samples = 8 if wide else 16 if vector and act_out0 != 'hardswish' else 256 %}
{% set packed_weights = false %}
{% set narrow = vector and not wide and not packed_weights %}
{% set sample_ds = cr.tail_ds ~ '.L' if packed_weights else ds %}
{% set block = 128 // (kh * kw) %}
{% set digits = 5 %}
{% set center = split and stride == 1 and ip > 1 and cin == groups == cout and in0_d2 == out0_d2 and out0_d2 <= op and padding < kh and kw - padding <= 4 %}
{# Four residual digits suffice for the short packed unit-stride dot product. #}
{% set short_dot = ip > 1 and op > 1 and stride == 1 and cin == groups == cout %}
{% set spatial = stride == 1 and not pack32 and cin == cout == groups and kh == kw == 3 and padding == 1 and in0_d3 == 128 and in0_d2 == stride*out0_d2 and out0_d3*stride == 128 and out0_d2 % op == 0 %}
{% macro shift(r, n) %}
{% for i in range((n|abs + 254) // 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{r}} {{[255, n|abs - 255*i]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro number(r, n) %}
    SET {{r}} CR0 ;;
{% for b in range(23, -1, -1) %}
{% if n >= 2**b %}
    {% if n >= 2**(b+1) %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**b) % 2 %}INC {{r}} 1 ;;{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}

{% macro vector_tap() %}
    {# Load a shifted window directly from the handed rows. #}
{% if narrow %}
    ADD LR11 LR9 LR8 ; SET LR14 {{cr.counts}}.H ; SET LR13 LR10 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    INC LR14 128 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    {{shift('LR14', -padding)}}
{% else %}
    ADD LR11 LR9 LR8 ; SET LR14 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 5 ;;
{% if wide %}
    ADD LR11 LR11 LR8 ;;
    BZ LR6 first_window ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    INC LR11 1 ; B center_window ;;
first_window:
    LD.MULT.CYCLIC LR12 {{cr.weights}} LR0 ;;
center_window:
{% else %}
    LD.MULT.CYCLIC LR12 {{cr.weights}} LR0 ;;
{% endif %}
    INC LR14 128 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    INC LR14 128 ;;
{% if wide %}
    BNZ LR6 zero_right ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ; B window_ready ;;
zero_right:
{% endif %}
    LD.MULT.CYCLIC LR12 {{cr.weights}} LR14 ;;
window_ready:
{% if not packed_weights %}
    SET LR13 LR10 ; SET LR14 {{cr.counts}}.H ; LD.MULT R0 LR10 {{cr.weights}} ;;
    {{shift('LR14', -padding)}}
{% endif %}
{% endif %}
{% if packed_weights %}
{% for digit in range(digits) %}
    SET LR13 LR7 ; SET LR12 LR10 ; SET LR14 {{cr.counts}}.H ;;
    {% if digit or padding %}{% if digit %}INC LR12 {{digit}} ;{% endif %}{% if padding %}DEC LR14 {{padding}} ;{% endif %} NOP ;;{% endif %}
{% for x in range(kw) %}
    MULT.RC.VE LR14 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD {% if loop.first %}; LD.MULT R0 LR12 {{cr.weights}}{% else %}; INC LR13 1 ; INC LR14 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% else %}
{% for x in range(kw) %}
{% for digit in range(3 if wide else 8) %}
    MULT.RC.VV LR14 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
    {% if not (x == kw - 1 and loop.last) %}; INC LR13 {{6 if wide and loop.last else 1}} ; LD.MULT R0 LR13 {{cr.weights}}{% endif %}
    {% if loop.first and x > 0 %}; INC LR14 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}

{# Packed weights occupy legal cyclic-window starts. Each product adds to
   its final spatial lane, including when a stencil crosses a physical row. #}
{% macro tap(x, pass=0) %}
{% set tag = x ~ '_' ~ pass %}
{% set dx = x - padding %}
{% set start = [0, (-dx + stride - 1) // stride]|max %}
{% set stop = [out0_d3, (in0_d3 - dx + stride - 1) // stride]|min %}
{% if stop > start %}
    SET LR13 LR7 ; SET LR15 CR0 ; SET LR14 LR0 ;;
    {{shift('LR15', [0,1,2,3,13][x])}}
{% if ip > 1 %}
    SET LR14 LR11 ; SET LR15 {{cr.counts}}.H ;;
    ADD LR15 LR15 {{cr.counts}}.H ;;
    INC LR15 {{128 + [0,1,2,3,13][x]}} ;;
{% if op == 1 and out0_d3 > 128 %}
    BNZ LR6 tap_end_{{tag}} ;;
{% endif %}
    {{shift('LR14', start * stride + dx - (0 if split else stride))}}
    {{shift('LR13', start - (0 if split else 1))}}
    {{shift('LR12', stop - start)}}
{% else %}
    {# y * pitch, then find the physical input chunk containing x. #}
    SET LR11 LR9 ; SET LR12 LR8 ;;
{% for b in range(6) %}
    {% if (ix // (2 ** b)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if 2 ** (b+1) <= ix %}ADD LR12 LR12 LR12 ;;{% endif %}
{% endfor %}
    SET LR12 {{'LR0' if split or pack32 else 'LR6'}} ;;
    {% if stride == 2 %}ADD LR12 LR12 LR12 ;;{% endif %}
    {{shift('LR12', dx)}}
{% if dx < 0 %}
    BGE.S LR12 CR0 x_valid_{{tag}} ;;
    {{shift('LR12', start*stride)}}
    {{shift('LR13', start)}}
x_valid_{{tag}}:
{% endif %}
    BGE.S LR12 {{cr.input_dims}}.H tap_end_{{tag}} ;;
    SET LR14 LR12 ;;
x_div_{{tag}}:
    BLT.S LR14 {{cr.counts}}.H load_x_{{tag}} ;;
    DEC LR14 128 ; INC LR11 1 ; B x_div_{{tag}} ;;
load_x_{{tag}}:
    LD.MULT R0 LR11 {{cr.in0}} ;;
    {{number('LR12', stop - 1)}}
    SUB LR12 LR12 {{'LR0' if split or pack32 else 'LR6'}} ;;
    BLT.S LR12 {{cr.counts}}.H x_bound_{{tag}} ;;
    SET LR12 {{cr.counts}}.H ;;
    DEC LR12 1 ;;
x_bound_{{tag}}:
{% if op > 1 or pack32 %}
    ADD LR12 LR12 LR7 ;;
{% endif %}
    BLT.S LR12 LR13 tap_end_{{tag}} ;;
{% endif %}
pixel_{{tag}}:
{% if split %}
    BGE.S LR13 {{cr.counts}}.H tap_end_{{tag}} ;;
    BLT.S LR13 CR0 next_x_{{tag}} ;;
{% endif %}
{% for digit in range(4) %}
    MULT.RC.VE LR15 LR14 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{cr.output_formats if pack32 else cr.full_ds}}.H{% if ip > 1 %} ; INC.MODP2 LR15 {{cr.counts}}.H 9{% if loop.first and not split %} ; INC LR14 {{stride}} ; INC LR13 1{% endif %}{% elif not loop.first %} ; INC LR15 128{% endif %}
    {% if loop.last and ip > 1 and not split %} ; DEC LR12 1 ; BLT.S CR1 LR12 pixel_{{tag}}
    {% elif loop.last and ip == 1 %} ; BLT.S LR13 LR12 next_x_{{tag}}
{% endif %} ;;
{% endfor %}
{% if split and ip > 1 %}
next_x_{{tag}}:
    INC LR14 {{stride}} ; INC LR13 1 ; DEC LR12 1 ; BLT.S CR1 LR12 pixel_{{tag}} ;;
{% elif split %}
    B tap_end_{{tag}} ;;
next_x_{{tag}}:
    SET LR15 CR0 ; INC LR14 {{stride}} ; INC LR13 1 ;;
    {{shift('LR15', [0,1,2,3,13][x])}}
    BLT.S LR12 LR13 tap_end_{{tag}} ;;
    BLT.S LR14 {{cr.counts}}.H pixel_{{tag}} ;;
    DEC LR14 128 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.in0}} ; B pixel_{{tag}} ;;
{% elif ip == 1 %}
    B tap_end_{{tag}} ;;
next_x_{{tag}}:
    DEC LR15 255 ; INC LR14 {{stride}} ; INC LR13 1 ;;
    DEC LR15 129 ; BLT.S LR14 {{cr.counts}}.H pixel_{{tag}} ;;
    DEC LR14 128 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.in0}} ; B pixel_{{tag}} ;;
{% endif %}
tap_end_{{tag}}:
    NOP ;;
{% endif %}
{% endmacro %}

{% if spatial and stride == 1 and out0_d2 >= 2 %}
{# Two rows carry the high and residual digits of the channel stencil.
   The convolution and the shifted LUT sweep share the same accumulator. #}
{% macro fast_row(label, ys, advance, bottom=false) %}
{{label}}:
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR5 ; SET LR12 CR0 ; SET LR14 LR5 ; SET LR13 CR0 ;;
    MULT.EE LR5 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD {% if ys[0] %}; INC LR12 {{3*ys[0]}} ; INC LR14 {{3*ys[0]}}{% endif %} ;;
    {% for y in ys %}
    {% set end_y = loop.last %}
    {% for x in range(3) %}
    MULT.RC.VE LR{{4+x}} LR12 0 {{['LR7','LR0','LR8'][x]}} {{ds}} {{q}} ; ACC.ADD ; INC LR12 1 ; INC LR14 1 ;;
    MULT.RC.VE LR{{4+x}} LR14 0 {{['LR7','LR0','LR8'][x]}} {{ds}} {{q}} ; ACC.ADD
      {% if x == 2 %}{% if end_y %}; LD.MULT R0 LR0 {{cr.weights}}{% else %}; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR5{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR3 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR0 ;;
    {% for i in range(1,8) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR13 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR13
      {% if i == 1 %}; LD.MULT R1 LR11 {{cr.weights}} ; SET LR14 CR1
      {% elif i == 6 %}; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0
      {% elif i == 7 %}; LD.MULT.CYCLIC LR14 {{cr.samples}} LR5{% endif %} ;;
    {% endfor %}
    {% for i in range(8) %}
    MULT.RC.VE {{'LR5' if i%2 else 'LR0'}} LR5 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
      {% if i < 6 %}; INC LR14 1 ; LD.MULT.CYCLIC LR14 {{cr.samples}} {{'LR5' if i%2 else 'LR0'}}
        {% if bottom and i == 5 %}; INC LR2 20{% endif %}
      {% elif i == 6 %}; LD.MULT R0 LR2 {{cr.weights}}
        {% if bottom %}; ADD LR12 LR2 CR1 ; SET LR10 CR0{% endif %}
      {% else %}; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; {{ 'INC' if advance > 0 else 'DEC' }} LR9 {{advance|abs}}
        ; LD.MULT R1 LR12 {{cr.weights}}
        {% if bottom %}; BLT.S LR2 {{cr.plane}} fast_top{% endif %}
        {% if label == 'fast_middle' %}; INC LR10 1 ; BLT.S LR10 LR15 fast_middle{% endif %}
      {% endif %}
      {% if i == 0 %}; ADD LR12 LR2 CR1{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR1 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR2 8 ; INC LR3 3 ; INC LR4 127 ;;
    INC LR5 128 ; INC LR6 129 ; DEC LR8 1 ;;
    INC LR11 2 ; DEC LR13 1 ; DEC LR1 1 ;;
    {{number('LR15', out0_d2-3 if out0_d2 >= 3 else 0)}}
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR13 ; INC LR13 1 ;;
    {% endfor %}
    SET LR10 CR0 ; SET LR12 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    INC LR12 1 ; LD.MULT R1 LR12 {{cr.weights}} ;;
    {{fast_row('fast_top',[1,2],-1)}}
    {% if out0_d2 > 2 %}
    {{fast_row('fast_middle',[0,1,2],-1)}}
    {% endif %}
    {{fast_row('fast_bottom',[0,1],1,true)}}
    HALT ;;
{% elif spatial %}
{# The generic LUT store does not feed R_ACC. Keep the sub-bin samples
   in scratch for reduction before packing the strided scanlines. #}
{% set n = 2 %}
{% set s = 4 if stride == 2 else 8 %}
{% set sq = oq %}
{# LR4..6: shifted windows in slot one. LR7..8: edge masks. #}
{% macro spatial_row(label, ys, last_slot) %}
{{label}}:
    SET LR12 LR2 ; SET LR14 LR9 ; SET LR13 CR0 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(n) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
      ; INC LR12 {{1 if not loop.last else 1+ys[0]*3*n}} ; LD.MULT R0 LR12 {{cr.weights}}
      {% if loop.last %}; INC LR14 {{ys[0]+1}} ;{% endif %} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR14 {{cr.in0}} LR5 ;;
    {% for y in ys %}
    {% set final_y = loop.last %}
    {% for x in range(3) %}
    {% for d in range(n) %}
    {% set row_end = loop.last and x == 2 %}
    MULT.RC.VV LR{{4+x}} R0 0 {{['LR7','LR0','LR8'][x]}} {{ds}} {{q}} ; ACC.ADD
    {% if not row_end %}
      ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}}
    {% elif not final_y %}
      ; INC LR14 1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR5
    {% else %}
      ; LD.MULT R0 LR0 {{cr.weights}} {% if stride == 1 %}; SET LR14 CR0{% endif %}
    {% endif %} ;;
    {% endfor %}
    {% if x == 2 and not final_y %}INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;{% endif %}
    {% endfor %}
    {% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR3 {{cr.weights}}
      ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR0 ;;
    {% for i in range(1,s) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR13 1
      ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR13
      {% if stride == 1 %}
        {% if loop.first %}; LD.MULT R1 LR11 {{cr.weights}}{% elif loop.last %}; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0{% endif %}
       {% elif loop.last %}; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0{% elif loop.first %}; LD.MULT R1 LR11 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% set sample_ptr = 'LR14' if stride == 1 else 'LR13' %}
    {% for i in range(s) %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ds}} {{sq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
       {% if not loop.last %}; {% if stride == 2 and loop.first %}SET LR13 CR1{% else %}INC {{sample_ptr}} 1{% endif %} ; LD.MULT.CYCLIC {{sample_ptr}} {{cr.samples}} LR0
      {% elif stride == 1 %}; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR9 1 ; INC LR10 1 {% if label == 'spatial_middle' %}; BLT.S LR10 LR15 spatial_middle{% endif %}
      {% else %}; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.samples}} {{'LR13' if last_slot else 'LR15'}} ; INC LR9 2 {% if last_slot %}; INC LR13 1{% else %}; SET LR13 CR0{% endif %}
      {% endif %} ;;
    {% endfor %}
    {% if stride == 2 and last_slot %}
    LD.MULT.CYCLIC LR13 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.STRIDE 64 on off LR11 ; LD.MULT.CYCLIC LR15 {{cr.samples}} LR0 ; SET LR13 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.STRIDE 64 on off LR0 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR3 3 ; INC LR4 127 ; INC LR5 128 ;;
    INC LR6 129 ; INC LR7 1 ; DEC LR8 1 ;;
    DEC LR9 2 ; INC LR2 8 ; INC LR11 2 ;;
    INC LR15 {{s+1}} ; DEC LR1 1 ; DEC LR13 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR13 ; INC LR13 1 ;;
{% endfor %}
    SET LR13 CR0 ;;
spatial_channel:
    SET LR10 CR0 ;;
    {{spatial_row('spatial_top',[1,2],false)}}
{% if stride == 2 %}
    {{spatial_row('spatial_second',[0,1,2],true)}}
    INC LR10 2 ;;
    BGE.S LR10 {{cr.output_dims}}.H spatial_next ;;
    {{spatial_row('spatial_first',[0,1,2],false)}}
    B spatial_second ;;
{% else %}
    {{number('LR15',out0_d2-2)}}
    {{spatial_row('spatial_middle',[0,1,2],false)}}
    {{spatial_row('spatial_bottom',[0,1],false)}}
{% endif %}
spatial_next:
    INC LR2 {{n*10}} ;;
    BLT.S LR2 {{cr.plane}} spatial_channel ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR2 8 ; DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
{% if narrow %}
    SET LR14 {{cr.counts}}.H ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{cr.weights}} LR14 ;;
{% endif %}
channel:
    SET LR5 CR0 {% if pack32 %}; SET LR6 CR0{% endif %} ;;
row:
{% if not pack32 %}
    SET LR6 CR0 ;;
chunk:
{% endif %}
    SET LR7 CR0 ; SET LR10 LR2 ; LD.MULT R0 LR10 {{cr.weights}} ;;
{% if split %}
    BZ LR6 bias_start ;;
    DEC LR7 2 ;;
bias_start:
{% endif %}
{% for digit in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR10 1
    {% if not loop.last %}; LD.MULT R0 LR10 {{cr.weights}}{% endif %} ;;
{% endfor %}
{% if center %}
    {# The first nine output scanlines align with the first packed input.
       Accumulate their center tap row in one vector instead of per pixel. #}
    BNZ LR6 slot ;;
    SET LR11 LR5 ; SET LR12 LR3 ; SET LR14 CR0 ;;
center_div:
    INC LR14 {{ip}} ;;
    BLT.S LR11 LR14 center_load ;;
    DEC LR11 {{ip}} ; INC LR12 1 ; SET LR14 CR0 ; B center_div ;;
center_load:
    SET LR14 {{cr.counts}}.H ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ;;
    LD.MULT.CYCLIC LR12 {{cr.in0}} LR14 ;;
    {{shift('LR14', -padding)}}
{% for x in range(kw) %}
    LD.MULT R0 LR10 {{cr.weights}} ;;
{% for digit in range(4) %}
    MULT.RC.VV LR14 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 {% if not loop.last %}; LD.MULT R0 LR10 {{cr.weights}}{% endif %} ;;
{% endfor %}
{% if not loop.last %}    INC LR14 1 ;;{% endif %}
{% endfor %}
{% endif %}
slot:
    SET LR9 LR3 ; SET LR10 LR2 ;;
    INC LR10 {{8 + (4 * kw if center else 0)}} ;;
input_channel:
    SET LR8 LR5 ;;
    {{shift('LR8', -padding)}}
ky:
{% if center %}
    BNZ LR6 center_scalar ;;
    SET LR15 {{cr.counts}}.H ;;
    DEC LR15 2 ;;
    BGE.S LR7 LR15 center_scalar ;;
    BEQ LR8 LR5 ky_next ;;
center_scalar:
{% endif %}
    BLT.S LR8 CR0 ky_next ;;
    BGE.S LR8 {{cr.input_dims}}.L ky_next ;;
{% if vector %}
    {{vector_tap()}}
{% else %}
    SET LR15 CR0 ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR15 ;;
{% for digit in range(1,4) %}
    INC LR15 128 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR15 ;;
{% endfor %}
    DEC LR10 3 ;;
{% if ip > 1 %}
    SET LR12 LR8 ; SET LR13 LR9 ; SET LR11 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 {{ip}} ;;
packed_div:
    BLT.S LR12 LR14 packed_load ;;
    DEC LR12 {{ip}} ; INC LR13 {{ix}} ; B packed_div ;;
packed_load:
    LD.MULT R0 LR13 {{cr.in0}} ; BZ LR12 packed_ready ;;
packed_rem:
    INC LR11 {{in0_d3}} ; DEC LR12 1 ; BLT.S CR1 LR12 packed_rem ;;
packed_ready:
{% endif %}
{% for x in range(kw) %}{{tap(x)}}{% endfor %}
{% endif %}
ky_next:
{% if packed_weights %}
    INC LR7 {{kw}} ;;
{% elif vector %}
    INC LR10 {{8 * kw}} ;;
{% elif short_dot or (ip > 1 and center) %}
    INC LR10 8 ;;
{% else %}
    INC LR10 4 ;;
    SET LR15 LR10 ;;
    INC.MODP2 LR15 LR0 3 ;;
    BNZ LR15 ky ;;
{% endif %}
    SET LR15 LR5 ;;
    {{shift('LR15', kh - padding - 1)}}
    INC LR8 1 ; BLT.S LR8 LR15 ky ;;
{% if packed_weights %}
    {{number('LR15', block * kh * kw)}}
    BLT.S LR7 LR15 block_ready ;;
    SET LR7 CR0 ; INC LR10 {{digits}} ;;
block_ready:
{% endif %}
    ADD LR9 LR9 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR9 LR15 input_channel ;;
{% if pack32 %}
    INC LR5 {{stride}} ; INC LR7 32 ; INC LR6 1 ;;
    SET LR15 CR0 ;;
    INC LR15 9 ;;
    BGE.S LR6 LR15 activation ;;
    BGE.S LR5 {{cr.output_dims}}.L activation ;;
    BLT.S LR7 {{cr.counts}}.H slot ;;
{% elif split %}
    INC LR5 {{stride}} ; INC LR7 14 ;;
    BGE.S LR5 {{cr.output_dims}}.L activation ;;
    BNZ LR6 second_slots ;;
    BLT.S LR7 {{cr.counts}}.H slot ;;
    B activation ;;
second_slots:
    SET LR15 CR0 ;;
    INC LR15 68 ;;
    BLT.S LR7 LR15 slot ;;
{% elif op > 1 %}
    INC LR5 {{stride}} ; INC LR7 {{out0_d3}} ;;
    BGE.S LR5 {{cr.output_dims}}.L activation ;;
    SET LR15 CR0 ;;
    INC LR15 {{op*out0_d3}} ;;
    BLT.S LR7 LR15 slot ;;
{% elif not wide %}
    INC LR6 128 ;;
{% endif %}
activation:
    {# Average sub-bin samples, preserving the original LUT store path. #}
{% if stride == 2 and in0_d3 <= 128 %}
    SET LR10 CR0 ;;
    INC LR10 6 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
{% endif %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR14 {{samples - 2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
         ; ACTIVATE.QUANTIZE generic {{sample_ds}} {{aq}} {{cr.samples}} LR10 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
         ; ACTIVATE.QUANTIZE generic {{sample_ds}} {{aq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample ;;
    INC LR11 1 ; SET LR10 CR0 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{aq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{aq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{aq}} ; ACC.ADD ;;
{% if wide %}
    {# The two 128-column source windows produce 64 output lanes each. #}
    BNZ LR6 finish_wide ;;
    INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.samples}} LR10 ; B chunk_wide ;;
finish_wide:
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.samples}} LR0 ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ;;
    SET LR10 CR0 ;;
    INC LR10 2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR10 ; ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{oq}} {{cr.out0}} LR1 ;;
    B row_next ;;
chunk_wide:
    INC LR6 128 ; B chunk ;;
{% endif %}
{% if pack32 %}
{% for n, sd in [(32,cr.tail_ds ~ '.L'), (64,cr.tail_ds ~ '.H'), (96,cr.input_formats ~ '.H')] %}
    SET LR14 CR0 ;;
    INC LR14 {{n}} ;;
    BEQ LR7 LR14 pack_store{{n}} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; B pack_finish ;;
{% for n, sd in [(32,cr.tail_ds ~ '.L'), (64,cr.tail_ds ~ '.H'), (96,cr.input_formats ~ '.H')] %}
pack_store{{n}}:
    ACTIVATE.QUANTIZE identity {{sd}} {{oq}} {{cr.out0}} LR1 ; B pack_finish ;;
{% endfor %}
pack_finish:
    SET LR14 CR0 ; INC LR1 1 ;;
    INC LR14 9 ;;
    BGE.S LR6 LR14 pad_one ;;
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    DEC LR14 4 ;;
    BLT.S LR6 LR14 pad_three ;;
    SET LR6 CR1 ;;
    INC LR6 1 ; B pack_pad ;;
pad_three:
    SET LR6 CR0 ;;
    INC LR6 3 ; B pack_pad ;;
pad_one:
    SET LR6 CR1 ;;
pack_pad:
    NOP ;;
pack_zero:
    ACTIVATE.QUANTIZE identity {{cr.full_ds}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; DEC LR6 1 ; BLT.S CR1 LR6 pack_zero ;;
    SET LR6 CR0 ; BLT.S LR5 {{cr.output_dims}}.L row ;;
    B channel_next ;;
{% elif split %}
    BNZ LR6 second_store ;;
    BGE.S LR7 {{cr.counts}}.H first_full ;;
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.H {{oq}} {{cr.out0}} LR1 ; B second_empty ;;
first_full:
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR6 1 ; DEC LR5 {{stride}} ; B chunk ;;
second_empty:
    INC LR1 1 ; SET LR10 CR0 ;;
    INC LR10 5 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.H {{oq}} {{cr.out0}} LR1 ; B row_next ;;
second_store:
    BGE.S LR5 {{cr.output_dims}}.L tail ;;
    ACTIVATE.QUANTIZE identity {{cr.input_formats}}.H {{oq}} {{cr.out0}} LR1 ; B row_next ;;
{% elif op > 1 %}
    BGE.S LR5 {{cr.output_dims}}.L tail ;;
{% else %}
    BGE.S LR6 {{cr.output_dims}}.H tail ;;
{% endif %}
{% if not split and not pack32 %}
    ACTIVATE.QUANTIZE identity {{ds if op == 1 else cr.input_formats ~ '.H'}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; B {{'row' if op > 1 else 'chunk'}} ;;
{% endif %}
{% if not pack32 %}
tail:
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{oq}} {{cr.out0}} LR1 ;;
row_next:
    INC LR1 1 {% if op == 1 %}; INC LR5 {{stride}}{% endif %} ;;
    BLT.S LR5 {{cr.output_dims}}.L row ;;
{% endif %}
channel_next:
    {{number('LR15', 8 + (4 * kw if center else 0) + (digits * ((cin // groups + block - 1) // block) if packed_weights else 8 * kh * (cin // groups) * (kw if vector else 1)))}}
    ADD LR2 LR2 LR15 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.counts}}.L channel ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ;;
    {{number('LR15', ix * ((in0_d2 + ip - 1) // ip) * cin)}}
    BLT.S LR3 LR15 channel ;;
    HALT ;;
{% endif %}
