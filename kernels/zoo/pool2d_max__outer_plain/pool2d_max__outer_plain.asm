{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% if in0_d2 <= 128 and h <= 128 %}
{# Each in-bounds input column is loaded once per output pixel. Its
   vertical taps all come from the same R0 row. #}
{% macro reduce_y(first) %}
    SET LR6 LR12 ; LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR7 1 ; INC LR11 1 ;;
    MULT.EE LR6 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR5 {{ one }} ; BGE.S LR6 LR13 column_done ;;
yrest_{{ first }}:
    MULT.EE LR6 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX LR5 {{ one }} ; INC LR6 1 ; BLT.S LR6 LR9 yrest_{{ first }} ;;
{% if not first %}    B column_done ;;{% endif %}
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
plane:
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
{% if padding %}    DEC LR0 {{ padding }} ;;{% endif %}
row:
    SET LR12 LR0 ; SET LR13 LR0 ; SET LR4 CR0 ;;
    INC LR13 {{ k - 1 }} ; BGE.S LR12 CR0 ylow_ok ;;
    SET LR12 CR0 ;;
ylow_ok:
    BLT.S LR13 {{ cr.height }} yhigh_ok ;;
    SET LR13 {{ cr.height }} ;;
    DEC LR13 1 ;;
yhigh_ok:
    SET LR9 LR13 ; SET LR5 CR0 ;;
    DEC LR9 1 {% if padding %}; DEC LR4 {{ padding }}{% endif %} ;;
pixel:
    SET LR11 LR4 ; SET LR14 LR4 ;;
    INC LR14 {{ k }} ; BGE.S LR11 CR0 xlow_ok ;;
    SET LR11 CR0 ;;
xlow_ok:
    ADD LR7 LR1 LR11 ; BLT.S LR14 {{ cr.width }} xhigh_ok ;;
    SET LR14 {{ cr.width }} ;;
xhigh_ok:
    DEC LR7 1 ;;
{{ reduce_y(true) }}
column_done:
    BGE.S LR11 LR14 pixel_done ;;
{{ reduce_y(false) }}
pixel_done:
    BEQ LR4 {{ cr.xend }} rowtail ; INC.MODP2 LR5 CR1 7 ;;
    BNZ LR5 advance ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
advance:
    INC LR4 {{ stride }} ; B pixel ;;
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
plane:
    SET LR0 CR0 ; SET LR3 CR0 ;;
{% if padding %}    DEC LR0 {{ padding }} ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 LR1 ;;
{% if padding %}    DEC LR4 {{ padding }} ;;
{% for _ in range(padding) %}    SUB LR8 LR8 {{ cr.segments }} ;;{% endfor %}{% endif %}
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
{% if not loop.last %}    INC LR11 1 ; ADD LR7 LR7 {{ cr.segments }} ;;
{% else %}    SET LR10 LR10 ;;
{% endif %}{% endfor %}
ynext:
    INC LR6 1 ; DEC LR14 1 ;;
    BNZ LR14 ytap ;;
    BEQ LR4 {{ cr.xend }} rowtail ; INC.MODP2 LR5 CR1 7 ;;
    BNZ LR5 advance ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
advance:
    INC LR4 {{ stride }} ; ADD LR8 LR8 {{ cr.xstep }} ; B pixel ;;
{% endif %}
rowtail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ;;
    INC LR0 {{ stride }} ; BLT.S LR3 {{ cr.rows }} row ;;
    INC LR15 1 ; ADD LR1 LR1 {{ cr.plane }} ;;
    BLT.S LR15 {{ cr.planes }} plane ;;
    HALT ;;
