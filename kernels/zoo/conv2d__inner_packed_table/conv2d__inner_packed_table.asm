{% set ip = 1 if in0_d3 < 14 else 2 if in0_d3 == 14 else [1, 128 // in0_d3]|max %}
{% set op = 1 if out0_d3 < 14 else [1, 128 // out0_d3]|max %}
{% set ix = (in0_d3 * ip + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
{% set wide = stride == 2 and ix == 2 and kw - padding <= 4 and out0_d3 <= 128 and op == 1 %}
{% set vector = wide or (ip == 1 and op == 1 and ix == 1 and stride == 1 and kw - padding <= 4) %}
{% set samples = 256 if vector and not wide else 64 %}
{% set packed_weights = vector and not wide and in0_d3 >= 16 %}
{% set sample_ds = cr.tail_ds ~ '.L' if packed_weights else ds %}
{% set block = 128 // (kh * kw) %}
{% set digits = 5 %}
{% set center = stride == 1 and ip == op and ip > 1 and cin == groups == cout and in0_d3 == out0_d3 and in0_d2 == out0_d2 and padding < kh and kw - padding <= 4 %}
{% set horizontal_dot = stride == 1 and in0_d3 == out0_d3 == 14 and cin == groups == cout %}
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

{% macro horizontal_tap() %}
    {# One horizontal dot per pixel, with coefficients placed at the
       source slot's lane positions. #}
    SET LR11 LR9 ; SET LR12 LR8 ; SET LR14 LR10 ;;
    SET LR15 CR0 ;;
    INC LR15 2 ;;
dot_row_div:
    BLT.S LR12 LR15 dot_row_load ;;
    DEC LR12 2 ; INC LR11 1 ; B dot_row_div ;;
dot_row_load:
    LD.MULT R0 LR11 {{cr.in0}} ; BZ LR12 dot_aligned ;;
    INC LR14 {{4 * out0_d3}} ;;
dot_aligned:
    SET LR13 LR7 ; SET LR12 LR14 ; SET LR15 LR7 ;;
    INC LR15 {{out0_d3 - 1}} ; LD.MULT.CYCLIC LR12 {{cr.weights}} LR0 ;;
dot_pixel:
{% for d in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{cr.full_ds}}.L
    {% if not loop.last %}; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.weights}} LR0{% endif %}
    {% if loop.last %}; BLT.S LR13 LR15 dot_next{% endif %} ;;
{% endfor %}
    B ky_next ;;
dot_next:
    INC LR13 1 ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.weights}} LR0 ; B dot_pixel ;;
{% endmacro %}

{% macro vector_tap() %}
    {# Load a shifted window directly from the handed rows. #}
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
{% for digit in range(8) %}
    MULT.RC.VV LR14 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
    {% if not (x == kw - 1 and loop.last) %}; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %}
    {% if loop.first and x > 0 %}; INC LR14 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}

{# Packed weights occupy legal cyclic-window starts. Each product adds to
   its final spatial lane, including when a stencil crosses a physical row. #}
{% macro tap(x) %}
{% set dx = x - padding %}
{% set start = [0, (-dx + stride - 1) // stride]|max %}
{% set stop = [out0_d3, (in0_d3 - dx + stride - 1) // stride]|min %}
{% if stop > start %}
    SET LR13 LR7 ; SET LR15 CR0 ; SET LR14 LR0 ;;
    {{shift('LR15', [0,1,2,3,13][x])}}
{% if ip > 1 %}
    {# The source slot base was recovered from the packed y coordinate. #}
    SET LR12 LR8 ; SET LR11 LR9 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ip}} ;;
packed_div_{{x}}:
    BLT.S LR12 LR15 packed_load_{{x}} ;;
    DEC LR12 {{ip}} ; INC LR11 {{ix}} ; B packed_div_{{x}} ;;
packed_load_{{x}}:
    LD.MULT R0 LR11 {{cr.in0}} ; SET LR15 CR0 ;;
    BZ LR12 packed_offset_{{x}} ;;
packed_rem_{{x}}:
    INC LR14 {{in0_d3}} ; DEC LR12 1 ; BLT.S CR1 LR12 packed_rem_{{x}} ;;
packed_offset_{{x}}:
    {{shift('LR15', [0,1,2,3,13][x])}}
{% if op == 1 and out0_d3 > 128 %}
    BNZ LR6 tap_end_{{x}} ;;
{% endif %}
    {{shift('LR14', start * stride + dx)}}
    {{shift('LR13', start)}}
    {{shift('LR12', stop - start - 1)}}
{% else %}
    {# y * pitch, then find the physical input chunk containing x. #}
    SET LR11 LR9 ; SET LR12 LR8 ;;
{% for b in range(6) %}
    {% if (ix // (2 ** b)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if 2 ** (b+1) <= ix %}ADD LR12 LR12 LR12 ;;{% endif %}
{% endfor %}
    SET LR12 LR6 ;;
    {% if stride == 2 %}ADD LR12 LR12 LR12 ;;{% endif %}
    {{shift('LR12', dx)}}
{% if dx < 0 %}
    BGE.S LR12 CR0 x_valid_{{x}} ;;
    {{shift('LR12', start*stride)}}
    {{shift('LR13', start)}}
x_valid_{{x}}:
{% endif %}
    BGE.S LR12 {{cr.input_dims}}.H tap_end_{{x}} ;;
    SET LR14 LR12 ;;
x_div_{{x}}:
    BLT.S LR14 {{cr.counts}}.H load_x_{{x}} ;;
    DEC LR14 128 ; INC LR11 1 ; B x_div_{{x}} ;;
load_x_{{x}}:
    LD.MULT R0 LR11 {{cr.in0}} ;;
    {{number('LR12', stop - 1)}}
    SUB LR12 LR12 LR6 ;;
    BLT.S LR12 {{cr.counts}}.H x_bound_{{x}} ;;
    SET LR12 {{cr.counts}}.H ;;
    DEC LR12 1 ;;
x_bound_{{x}}:
{% if op > 1 %}
    ADD LR12 LR12 LR7 ;;
{% endif %}
    BLT.S LR12 LR13 tap_end_{{x}} ;;
{% endif %}
pixel_{{x}}:
{% for digit in range(4) %}
    MULT.RC.VE LR15 LR14 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{cr.full_ds}}.H{% if not loop.first %} ; INC LR15 128{% endif %}
{% if loop.last and ip > 1 %} ; DEC LR12 1 ; BLT.S CR0 LR12 packed_next_{{x}}
{% elif loop.last %} ; BLT.S LR13 LR12 next_x_{{x}}
{% endif %} ;;
{% endfor %}
{% if ip > 1 %}
    B tap_end_{{x}} ;;
packed_next_{{x}}:
    DEC LR15 255 ; INC LR14 {{stride}} ; INC LR13 1 ;;
    DEC LR15 129 ; B pixel_{{x}} ;;
{% else %}
    B tap_end_{{x}} ;;
next_x_{{x}}:
    DEC LR15 255 ; INC LR14 {{stride}} ; INC LR13 1 ;;
    DEC LR15 129 ; BLT.S LR14 {{cr.counts}}.H pixel_{{x}} ;;
    DEC LR14 128 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.in0}} ; B pixel_{{x}} ;;
{% endif %}
tap_end_{{x}}:
    NOP ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR2 8 ; DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
channel:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ;;
chunk:
    SET LR7 CR0 ; SET LR10 LR2 ; LD.MULT R0 LR10 {{cr.weights}} ;;
{% for digit in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR10 1
    {% if not loop.last %}; LD.MULT R0 LR10 {{cr.weights}}{% endif %} ;;
{% endfor %}
{% if center %}
    {# The center stencil row is aligned across all packed output slots. #}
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
    BEQ LR8 LR5 ky_next ;;
{% endif %}
    BLT.S LR8 CR0 ky_next ;;
    BGE.S LR8 {{cr.input_dims}}.L ky_next ;;
{% if horizontal_dot %}
    {{horizontal_tap()}}
{% elif vector %}
    {{vector_tap()}}
{% else %}
    SET LR15 CR0 ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR15 ;;
{% for digit in range(1,4) %}
    INC LR15 128 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR15 ;;
{% endfor %}
    DEC LR10 3 ;;
{% for x in range(kw) %}{{tap(x)}}{% endfor %}
{% endif %}
ky_next:
{% if horizontal_dot %}
    INC LR10 {{8 * out0_d3}} ;;
{% elif packed_weights %}
    INC LR7 {{kw}} ;;
{% elif vector %}
    INC LR10 {{8 * kw}} ;;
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
{% if op > 1 %}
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
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR14 {{samples - 2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{sample_ds}} {{oq}} {{cr.samples}} LR10 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{sample_ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample ;;
    INC LR11 1 ; SET LR10 CR0 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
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
{% if op > 1 %}
    BGE.S LR5 {{cr.output_dims}}.L tail ;;
{% else %}
    BGE.S LR6 {{cr.output_dims}}.H tail ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ds if op == 1 else cr.tail_ds ~ '.H'}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; B {{'row' if op > 1 else 'chunk'}} ;;
tail:
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{oq}} {{cr.out0}} LR1 ;;
row_next:
    INC LR1 1 {% if op == 1 %}; INC LR5 {{stride}}{% endif %} ;;
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    {{number('LR15', 8 + (4 * kw if center else 0) + (8 * kh * out0_d3 if horizontal_dot else digits * ((cin // groups + block - 1) // block) if packed_weights else 8 * kh * (cin // groups) * (kw if vector else 1)))}}
    ADD LR2 LR2 LR15 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.counts}}.L channel ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ;;
    {{number('LR15', ix * ((in0_d2 + ip - 1) // ip) * cin)}}
    BLT.S LR3 LR15 channel ;;
    HALT ;;
