{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set single_segment = in0_d2 <= 128 %}
{% macro ytaps(first_column) %}
{% for tap in range(k) %}
    MULT.EE LR6 CR1 0 LR12 {{ full }} {{ q }} ; AGG.MAX{% if first_column and loop.first %}.FIRST{% endif %} LR5 {{ one }} ; INC LR6 1{% if not loop.last %} ; BEQ LR6 LR14 column_done{% elif first_column %} ; B column_done{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro vector_tap(first) -%}
MULT.RC.VE LR0 CR1 0 LR12 {{ full }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR5 {{ cr.tail }}.H
{%- endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
plane:
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
{% if padding %}    DEC LR0 {{ padding }} ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR8 LR1 ;;
{% if padding %}    DEC LR4 {{ padding }} ;;
{% for _ in range(padding) %}    DEC LR8 {{ (in0_d2 + 127) // 128 }} ;;{% endfor %}{% endif %}
{% if single_segment %}
{# Clip Y once per output row; each loaded column supplies all its Y taps. #}
    SET LR13 LR0 ; SET LR14 LR0 ; SET LR12 CR0 ; BGE.S LR0 CR0 ystart_ready ;;
    SET LR13 CR0 ;;
ystart_ready:
    INC LR14 {{ k - 1 }} ; DEC LR13 1 ;;
    BLT.S LR14 {{ cr.height }} pixel_bounds ;;
    SET LR14 {{ cr.height }} ;;
    DEC LR14 1 ;;
pixel_bounds:
{# The cyclic vector window supports starts within three lanes of a
   16-lane boundary. Use a single reduction for a full Y window there. #}
    SET LR9 CR0 ; BLT.S LR0 CR0 ymode_ready ;;
    SET LR6 LR0 ;;
    INC LR6 {{ k - 1 }} ;;
    BGE.S LR6 {{ cr.height }} ymode_ready ;;
    SET LR6 LR0 ;;
    INC.MODP2 LR6 CR0 4 ; INC LR12 4 ;;
    BLT.S LR6 LR12 vector_row ;;
    INC LR12 9 ;;
    BLT.S LR6 LR12 scalar_row ;;
vector_row:
    SET LR9 CR1 ;;
scalar_row:
    SET LR12 CR0 ;;
ymode_ready:
    DEC LR14 1 ;;
pixel:
    SET LR7 LR8 ; SET LR10 LR4 ; SET LR11 LR4 ; BGE.S LR4 CR0 xstart_ready ;;
    SUB LR7 LR7 LR4 ; SET LR10 CR0 ;;
xstart_ready:
    INC LR11 {{ k - 1 }} ; SET LR6 LR13 ;;
    BLT.S LR11 {{ cr.width }} column_start ;;
    SET LR11 {{ cr.width }} ;;
    DEC LR11 1 ;;
column_start:
    BNZ LR9 vector_columns ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
first_tap:
    {{ ytaps(true) }}
next_column:
    {{ ytaps(false) }}
column_done:
    INC LR10 1 ; INC LR7 1 ; SET LR6 LR13 ; BEQ LR10 LR11 pixel_done ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; B next_column ;;
vector_columns:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; BEQ LR10 LR11 vector_single ;;
    DEC LR11 1 ;;
    {{ vector_tap(true) }} ; INC LR7 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; BGE.S LR10 LR11 vector_last ;;
vector_next:
    {{ vector_tap(false) }} ; INC LR7 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; BLT.S LR10 LR11 vector_next ;;
vector_last:
    {{ vector_tap(false) }} ; B pixel_done ;;
vector_single:
    {{ vector_tap(true) }} ;;
pixel_done:
{% else %}
pixel:
    SET LR6 LR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ k }} ;;
ytap:
    BLT.S LR6 CR0 ynext ;;
    BGE.S LR6 {{ cr.height }} ynext ;;
    SET LR12 CR0 ; SET LR13 LR6 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
ysegment:
    BLT.S LR13 LR10 yready ;;
    DEC LR13 128 ; INC LR12 1 ; B ysegment ;;
yready:
    ADD LR7 LR8 LR12 ; SET LR11 LR4 ; SET LR10 CR0 ;;
    SET LR12 CR0 ;;
{% for x in range(k) %}
    BLT.S LR11 CR0 xnext_{{ x }} ;;
    BGE.S LR11 {{ cr.width }} xnext_{{ x }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    BNZ LR9 more_{{ x }} ;;
    MULT.EE LR13 CR1 0 LR12 {{ full }} {{ q }} ; AGG.MAX.FIRST LR5 {{ one }} ; SET LR9 CR1 ; B xnext_{{ x }} ;;
more_{{ x }}:
    MULT.EE LR13 CR1 0 LR12 {{ full }} {{ q }} ; AGG.MAX LR5 {{ one }} ;;
xnext_{{ x }}:
{% if not loop.last %}    INC LR11 1 ; INC LR7 {{ (in0_d2 + 127) // 128 }} ;;
{% else %}    SET LR10 LR10 ;;
{% endif %}{% endfor %}
ynext:
    INC LR6 1 ; DEC LR14 1 ;;
    BNZ LR14 ytap ;;
{% endif %}
    BEQ LR4 {{ cr.xend }} rowtail ; INC.MODP2 LR5 CR1 7 ;;
    BNZ LR5 advance ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
advance:
    INC LR4 {{ stride }} ; ADD LR8 LR8 {{ cr.xstep }} ; B pixel ;;
rowtail:
{% if out0_d3 <= 64 %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} packed_continue ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.{% if out0_d2 % 2 %}H{% else %}L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B plane_done ;;
packed_continue:
    SET LR6 LR3 ;;
    INC.MODP2 LR6 CR0 1 ;;
    BNZ LR6 packed_next ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR5 CR0 ;;
    INC LR2 1 ; INC LR0 {{ stride }} ; B row ;;
packed_next:
    INC LR0 {{ stride }} ; B row ;;
plane_done:
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ; SET LR5 CR0 ;;
    INC LR0 {{ stride }} ; BLT.S LR3 {{ cr.rows }} row ;;
{% endif %}
    INC LR15 1 ; ADD LR1 LR1 {{ cr.plane }} ;;
    BLT.S LR15 {{ cr.planes }} plane ;;
    HALT ;;
