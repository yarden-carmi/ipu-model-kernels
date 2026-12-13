{# A tile is one output channel across up to 128 positions. Keep both
   weight planes for a K chunk resident while streaming those positions. #}
{% set inputq = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro product(reg) -%}
    MULT.RC.VV LR0 {{ reg }} 0 LR0 {{ full }} {{ inputq }} ; AGG.SUM LR2 {{ full }}
{%- endmacro %}
{% macro tile(id, count, ds) %}
    SET LR1 LR12 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
    DEC LR4 1 ;;
{% if bias %}
    SET LR3 LR14 ; LD.MULT R0 LR14 {{ cr.b }} ;;
    INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ inputq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ inputq }} ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ inputq }} ; ACC.ADD.FIRST ;;
{% endif %}
{{ id }}_chunk:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR2 CR0 ;;
    LD.MULT R1 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR3 LR1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; DEC LR2 1 ;;
{% if count > 1 %}
{{ id }}_position:
    {{ product('R0') }} ; INC LR2 1 ; ADD LR3 LR3 {{ cr.chunks }} ;;
    {{ product('R1') }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR2 LR6 {{ id }}_position ;;
{% endif %}
    {{ product('R0') }} ; INC LR2 1 ; DEC LR8 1 ;;
    {{ product('R1') }} ; INC LR1 1 ; BNE LR8 CR0 {{ id }}_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    SET LR9 {{ cr.out0_d0 }} ; DEC LR7 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
feature:
    SET LR12 LR5 ;;
{% set full_tiles = out0_d1 // 128 %}
{% set tail = out0_d1 % 128 %}
{% if full_tiles %}
    SET LR6 CR0 ; SET LR13 CR0 ;;
    INC LR6 126 ; INC LR13 {{ full_tiles % 256 }} ;;
{% for i in range(full_tiles // 256) %}
    INC LR13 128 ; INC LR13 128 ;;
{% endfor %}
full_tile:
    {{ tile('full', 128, cr.full) }}
    SET LR12 LR3 ;;
    {# LR3 is the last chunk of the last position. #}
    INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 full_tile ;;
{% endif %}
{% if tail %}
    SET LR6 CR0 ;;
{% if tail > 2 %}
    INC LR6 {{ tail - 2 }} ;;
{% endif %}
    {{ tile('tail', tail, cr.tail) }}
{% endif %}
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR14 2 ; BNE LR11 CR1 feature ;;
    ADD LR5 LR5 LR15 ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
