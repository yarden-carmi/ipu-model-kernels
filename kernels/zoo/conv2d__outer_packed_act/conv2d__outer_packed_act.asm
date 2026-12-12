{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pitch = (3 * in0_d2 + 127) // 128 %}
{% set nt = 3 * kh %}

{# A column contains consecutive RGB triples. R0:R1 can address a
   complete vertical stencil even if it straddles physical rows. #}
{% macro pixels(tag, cross=false, clipped=false) %}
    SET LR3 CR0 ; ADD LR10 LR9 {{cr.bounds}}.H ;;
    LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ; INC LR10 {{pitch}} {% if padding %}; DEC LR3 {{padding * pitch}}{% endif %} ;;
{{tag}}_x:
    SET LR4 CR0 ; ADD LR5 LR3 LR9 ; ADD LR6 LR3 LR9 ;;
    INC LR6 {{kw * pitch}} {% if padding %}; BGE.S LR5 LR9 {{tag}}_right{% endif %} ;;
{% if padding %}
{{tag}}_left:
    INC LR5 {{pitch}} ; INC LR4 {{nt}} ;;
    BLT.S LR5 LR9 {{tag}}_left ;;
{{tag}}_right:
    BLT.S LR6 LR10 {{tag}}_bias ;;
    SET LR6 LR10 ;;
{% endif %}
{{tag}}_bias:
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 ;;
{{tag}}_tap:
    LD.MULT R0 LR5 {{cr.in0}} {% if cross %}; ADD LR8 LR5 CR1{% endif %} ;;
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
    ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.residual_tmp}} LR0 ; SET LR8 LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.residual_tmp}} LR0 ; INC LR8 {{nt * kw + 1}} ;;
    LD.MULT R1 LR8 {{cr.weights}} ;;
    MULT.RC.VE LR15 LR14 0 LR0 {{full}} {{qi}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR3 {{stride * pitch}} ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ; BLT.S LR3 {{cr.output_ends}}.L {{tag}}_x ;;
    B next_y ;;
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
clipped_row:
    BLT.S LR10 LR14 clipped_single ;;
    {{ pixels('clipped_cross', true, true) }}
clipped_single:
    {{ pixels('clipped_one', false, true) }}
next_y:
    INC LR2 {{3 * stride}} ; BLT.S LR2 {{cr.output_ends}}.H row ;;
    HALT ;;
