{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% if cin != 3 or cout > 64 %}
{# Stream one output-channel block at a time, in kx/ky/input-channel order.
   Bounds are checked before loading any row of the packed input column. #}
{% set pitch = (cin * in0_d2 + 127) // 128 %}
{% set chunks = (cin + 127) // 128 %}
{% set lanes = [cin, 128] | min %}
{% macro adjust(reg, amount) %}
{% for i in range(0, amount|abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{reg}} {{[255, amount|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro advance(row, lane, tag) %}
{% if cin >= 128 %}
    INC {{row}} {{chunks}} ;;
{% else %}
    INC {{lane}} {{cin}} ;;
    BLT.S {{lane}} {{cr.full}}.H {{tag}} ;;
    DEC {{lane}} 128 ; INC {{row}} 1 ;;
{{tag}}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR14 CR0 ;;
    DEC LR1 1 ;;
    {{ adjust('LR14', -padding) }}
{% if cin >= 128 %}
    {{ adjust('LR3', -padding * chunks) }}
{% else %}
    {{ adjust('LR3', (-padding * cin) // 128) }}
    {{ adjust('LR4', (-padding * cin) % 128) }}
{% endif %}
wide_y:
    SET LR5 {{cr.bounds}}.L ;;
wide_x:
    SET LR9 CR0 ; SET LR2 CR0 ;;
wide_o:
    LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; SET LR11 LR5 ; ADD LR6 LR5 {{cr.bounds}}.H ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR9 1 ;;
wide_kx:
    BLT.S LR11 CR0 wide_skip_x ;;
    BGE.S LR11 {{cr.xlimit}}.L wide_skip_x ;;
    SET LR12 LR14 ; SET LR15 LR4 ; ADD LR7 LR11 LR3 ;;
{% for ky in range(kh) %}
    BLT.S LR12 CR0 wide_skip_y{{ky}} ;;
    BGE.S LR12 {{cr.ylimit}}.L wide_skip_y{{ky}} ;;
    SET LR13 LR7 ; SET LR8 LR15 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if cin == 3 %}
    SET LR10 {{cr.full}}.H ; INC LR13 1 ;;
    DEC LR10 2 ;;
    BLT.S LR15 LR10 wide_same_row{{ky}} ;;
    LD.MULT R1 LR13 {{cr.in0}} ;;
wide_same_row{{ky}}:
{% endif %}
    ADD LR10 LR15 {{cr.lanes}}.L ; DEC LR8 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ;;
{% for ck in range(chunks) %}
wide_ic{{ky}}_{{ck}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR8 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; BLT.S LR8 LR10 wide_ic{{ky}}_{{ck}} ;;
{% if not loop.last %}
    INC LR13 1 ; SET LR8 CR0 ; LD.MULT R0 LR13 {{cr.in0}} ;;
    DEC LR8 1 ;;
{% endif %}
{% endfor %}
    B wide_next_y{{ky}} ;;
wide_skip_y{{ky}}:
    ADD LR9 LR9 {{cr.lanes}}.H ;;
wide_next_y{{ky}}:
{% if not loop.last %}
    INC LR12 1 ;;
    {{ advance('LR7', 'LR15', 'wide_advance' ~ ky) }}
{% endif %}
{% endfor %}
    B wide_next_x ;;
wide_skip_x:
    ADD LR9 LR9 {{cr.ylimit}}.H ;;
wide_next_x:
    ADD LR11 LR11 {{cr.xlimit}}.H ; BLT.S LR11 LR6 wide_kx ;;
{% if cout <= 64 %}
    ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.residual_tmp}} LR0 ; SET LR13 {{cr.tail}}.H ; LD.MULT R1 LR13 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR0 {{cr.residual_tmp}} LR0 ; SET LR8 {{cr.full}}.H ; SET LR10 CR0 ;;
    INC LR10 64 ; MULT.RC.VE LR10 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% else %}
{% if cout % 128 %}
    BEQ LR2 {{cr.oc}}.L wide_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{cr.oc}}.L wide_o ;;
{% if cout % 128 %}
wide_tail:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endif %}
    ADD LR5 LR5 {{cr.oc}}.H ; BLT.S LR5 {{cr.output_ends}}.L wide_x ;;
{% for i in range(stride) %}
    {{ advance('LR3', 'LR4', 'wide_advance_out' ~ i) }}
{% endfor %}
    INC LR14 {{stride}} ; BLT.S LR14 {{cr.output_ends}}.H wide_y ;;
    HALT ;;
{% else %}
{% set pitch = (3 * in0_d2 + 127) // 128 %}
{% set nt = 3 * kh %}
{% set left_count = (padding + stride - 1) // stride %}
{% set middle_stop = [out0_d3, (in0_d3 + padding - kw) // stride + 1] | min %}
{% set fast_x = middle_stop > left_count %}

{# A column contains consecutive RGB triples. R0:R1 can address a
   complete vertical stencil even if it straddles physical rows. #}
{% macro pixels(tag, cross=false, clipped=false, middle=false) %}
{% if not middle %}
    SET LR3 CR0 ; ADD LR10 LR9 {{cr.bounds}}.H ;;
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ; INC LR10 {{pitch}} {% if padding %}; DEC LR3 {{padding * pitch}}{% endif %} ;;
{% if not cross %}
    SET LR8 {{cr.tail}}.H ; LD.MULT R1 LR8 {{cr.weights}} ;;
{% endif %}
{% endif %}
{{tag}}_x:
{% if middle %}
    ADD LR5 LR3 LR9 ; SET LR4 CR1 ; ADD LR6 LR3 LR9 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 ; INC LR6 {{kw * pitch}} ;;
{% else %}
{% if fast_x and not clipped %}
    BEQ LR3 {{cr.xlimit}}.H {{tag}}_middle_x ;;
{% endif %}
    SET LR4 CR0 ; ADD LR5 LR3 LR9 ; ADD LR6 LR3 LR9 ;;
    INC LR6 {{kw * pitch}} {% if padding %}; BGE.S LR5 LR9 {{tag}}_right{% endif %} ;;
{% if padding %}
{{tag}}_left:
    INC LR5 {{pitch}} ; INC LR4 {{nt}} ;;
    BLT.S LR5 LR9 {{tag}}_left ;;
{{tag}}_right:
    LD.MULT R0 LR5 {{cr.in0}} {% if cross %}; ADD LR8 LR5 CR1{% endif %} ; BLT.S LR6 LR10 {{tag}}_bias ;;
    SET LR6 LR10 ;;
{% endif %}
{{tag}}_bias:
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 {% if padding %}; B {{tag}}_loaded{% endif %} ;;
{% endif %}
{{tag}}_tap:
    LD.MULT R0 LR5 {{cr.in0}} {% if cross %}; ADD LR8 LR5 CR1{% endif %} ;;
{{tag}}_loaded:
{% if cross %}
    LD.MULT R1 LR8 {{cr.in0}} ;;
{% endif %}
{% if clipped %}
    ADD LR4 LR4 LR11 ; SUB LR8 LR7 CR1 ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 ;;
{{tag}}_y:
{% endif %}
{% for i in range(3 if clipped else nt) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 ; {{ 'SET LR8 LR7' if not clipped and loop.first else 'INC LR8 1' }}{% if loop.last %}{% if clipped %}; BLT.S LR8 LR12 {{tag}}_y{% else %}; BLT.S LR5 LR6 {{tag}}_tap{% endif %}{% elif not clipped and loop.revindex == 2 %}; INC LR5 {{pitch}}{% endif %} ;;
{% endfor %}
{% if clipped %}
    ADD LR4 LR4 LR13 ; INC LR5 {{pitch}} ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 ;;
    BLT.S LR5 LR6 {{tag}}_tap ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.residual_tmp}} LR0 {% if cross %}; SET LR8 {{cr.tail}}.H ; LD.MULT R1 LR8 {{cr.weights}}{% endif %} ;;
    LD.MULT.CYCLIC LR0 {{cr.residual_tmp}} LR0 ;;
    MULT.RC.VE LR15 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR3 {{stride * pitch}} ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ; BLT.S LR3 {{cr.xlimit ~ '.L' if middle else cr.output_ends ~ '.L'}} {{tag}}_x ;;
{% if middle and middle_stop < out0_d3 %}
    B {{tag[:-7]}}_x ;;
{% else %}
    B next_y ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR14 {{cr.full}}.H ; SET LR15 CR0 ;;
    INC LR15 64 {% if padding %}; DEC LR2 {{3 * padding}}{% endif %} ;;
row:
    SET LR7 LR2 ; SET LR12 LR2 ; SET LR9 CR0 ;;
    INC LR12 {{nt - 3}} ; SET LR11 CR0 ; SET LR13 CR0 ;;
    BGE.S LR7 CR0 clip_bottom ;;
    SUB LR11 LR0 LR7 ; SET LR7 CR0 ;;
clip_bottom:
    BLT.S LR12 {{cr.bounds}}.L split_y ;;
    SUB LR13 LR12 {{cr.bounds}}.L ; SET LR12 {{cr.bounds}}.L ;;
split_y:
    BLT.S LR7 LR14 select_y ;;
    DEC LR7 128 ; DEC LR12 128 ; INC LR9 1 ; B split_y ;;
select_y:
    ADD LR10 LR12 CR1 ;;
    INC LR10 1 ;;
    BNE LR11 CR0 clipped_row ;;
    BNE LR13 CR0 clipped_row ;;
    BLT.S LR10 LR14 ordinary_row ;;
    {{ pixels('cross', true) }}
ordinary_row:
    {{ pixels('ordinary') }}
{% if fast_x %}
    {{ pixels('cross_middle', true, false, true) }}
    {{ pixels('ordinary_middle', false, false, true) }}
{% endif %}
clipped_row:
    BLT.S LR10 LR14 clipped_single ;;
    {{ pixels('clipped_cross', true, true) }}
clipped_single:
    {{ pixels('clipped_one', false, true) }}
next_y:
    INC LR2 {{3 * stride}} ; BLT.S LR2 {{cr.output_ends}}.H row ;;
    HALT ;;
{% endif %}
