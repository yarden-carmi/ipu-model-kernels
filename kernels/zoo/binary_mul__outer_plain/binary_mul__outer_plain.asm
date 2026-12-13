{% set blocks = (in0_d1 + 127) // 128 %}
{% set pack = [1, 128 // in0_d1] | max %}
{% set ds = cr.active ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_c1 ~ '.L' %}
{# Only slot zero carries a pixel. Its zero tail and the empty slot three
   isolate its channel segment when shifting it into a packed output row. #}
{% macro group(steady) %}
{% for p in range(4) %}
{% set k = p % pack %}
{% set slot = ['LR0', 'LR3', 'LR12', 'LR13'][k] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD{% if k == 0 %}.FIRST{% endif %} ;;
    MULT.RC.VV {{ slot }} R1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD {% if k != pack-1 %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.rowstep }}{% endif %} ;;
{% if k == pack-1 %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ; INC LR8 {{ blocks }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 {% if p < 3 or steady %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.rowstep }}{% endif %}{% if p == 3 and steady %} ; DEC LR10 1 ; BNE LR10 CR1 height_group{% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR4 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; DEC LR3 {{ in0_d1 if pack > 1 else 0 }} ; DEC LR12 64 ;;
    DEC LR13 96 ;;
{% if blocks > 1 %}
    SET LR14 CR0 ;;
    INC LR14 {{ blocks - 1 }} ;;
{% endif %}
chunk:
    LD.MULT R0 LR4 {{ cr.c0 }} ; SET LR5 LR4 ; SET LR8 LR4 ; SET LR11 {{ cr.in0_d0 }} ;;
    LD.MULT R1 LR4 {{ cr.c2 }} ; DEC LR8 {{ blocks }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.c1 }} LR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c3 }} LR2 ;;
batch:
    SET LR6 LR5 ; SET LR9 {{ cr.in0_d3 }} ;;
column:
    SET LR7 LR6 ; SET LR10 {{ cr.groups }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR10 1 ; BEQ LR10 CR1 height_tail ;;
height_group:
    {{ group(true) }}
height_tail:
    {{ group(false) }}
    INC LR6 {{ blocks }} ; DEC LR9 1 ; BNE LR9 CR1 column ;;
    ADD LR5 LR5 LR15 ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
{% if blocks > 1 %}
    INC LR4 1 ; BLT.S LR4 LR14 chunk ;;
{% endif %}
    HALT ;;
