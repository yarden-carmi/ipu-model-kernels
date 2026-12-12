{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% macro tap(first='') %}
    MULT.EE LR6 CR1 0 LR3 {{ full }} {{ q }} ; AGG.MAX{{ first }} LR10 {{ one }}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
plane:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
row:
    {# Hoist vertical clipping and lane decomposition out of the pixel loop. #}
    SET LR14 LR2 ; SET LR15 LR2 ; SET LR7 CR0 ;;
    BGE.S LR14 CR0 y_low ; INC LR15 {{ k }} ;;
    SET LR14 CR0 ;;
y_low:
    BLT.S LR15 {{ cr.height }} y_high ;;
    SET LR15 {{ cr.height }} ;;
y_high:
    SET LR3 CR0 ;;
    INC LR3 128 ;;
y_div:
    BLT.S LR14 LR3 y_ready ;;
    DEC LR14 128 ; INC LR7 1 ; B y_div ;;
y_ready:
    SET LR4 CR0 ; SET LR12 LR13 ; SET LR10 CR0 ;;
{% if padding %}
    DEC LR4 {{ padding }} ;;
{% for _ in range(padding) %}    SUB LR12 LR12 {{ cr.segments }} ;;{% endfor %}
{% endif %}
pixel:
    SET LR5 LR2 ; SET LR6 LR14 ; SET LR11 LR7 ;;
    BGE.S LR5 CR0 pixel_y ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
pixel_y:
    SET LR8 LR4 ; ADD LR9 LR12 LR11 ;;
x_low:
    BGE.S LR8 CR0 x_ready ;;
    INC LR8 1 ; ADD LR9 LR9 {{ cr.segments }} ; B x_low ;;
x_ready:
    {# LR9 and LR8 name the first valid column, LR3 the exclusive end. #}
    SET LR3 LR4 ;;
    INC LR3 {{ k }} ;;
    BLT.S LR3 {{ cr.width }} x_high ;;
    SET LR3 {{ cr.width }} ;;
x_high:
    SUB LR8 LR3 LR8 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    SET LR3 CR0 ;;
    {# Seed only on the first vertical tap. The x loop then includes that seed. #}
    BNE LR5 LR2 check_top ;;
seed:
    {{ tap('.FIRST') }} ; B x_start ;;
check_top:
    BNE LR5 CR0 x_start ;;
    B seed ;;
x_start:
    {# Load a tap ahead, then drain the last tap without reading past the window. #}
    BEQ LR8 CR1 x_last ; DEC LR8 1 ;;
x_tap:
    {# Width spans input memory rows, not lanes. Reduce each column's height
       sample into the output width lane without staging a transposed plane. #}
    {{ tap() }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; BGT.S LR8 CR1 x_tap ; DEC LR8 1 ; ADD LR9 LR9 {{ cr.segments }} ;;
x_last:
    {{ tap() }} ; INC LR5 1 ;;
    BGE.S LR5 LR15 pixel_done ; INC.MODP2 LR6 CR1 7 ;;
    BNZ LR6 pixel_y ;;
    INC LR11 1 ; B pixel_y ;;
pixel_done:
    BEQ LR4 {{ cr.xend }} row_tail ; INC.MODP2 LR10 CR1 7 ;;
    BNZ LR10 advance_x ;;
    {{ store(full) }}
    INC LR0 1 ;;
advance_x:
    INC LR4 {{ stride }} ;;
{% for _ in range(stride) %}    ADD LR12 LR12 {{ cr.segments }} ;;{% endfor %}
    B pixel ;;
row_tail:
    {{ store(cr.tail ~ '.L') }}
    BEQ LR2 {{ cr.yend }} plane_done ; INC LR0 1 ;;
    INC LR2 {{ stride }} ; B row ;;
plane_done:
    BEQ LR1 {{ cr.planes }} done ;;
    INC LR1 1 ; ADD LR13 LR13 {{ cr.plane_rows }} ; B plane ;;
done:
    HALT ;;
