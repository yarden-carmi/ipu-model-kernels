{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro row(left, center, right, first, tail='') %}
    MULT.RC.VE {{ center }} {{ cr.up }} 0 LR0 {{ ds }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }} {% if tail %}; {{ tail }}{% endif %} ;;
    MULT.RC.VE {{ left }} {{ cr.up }} 0 LR7 {{ cr.mask }}.L {{ q }} ; ACC.MAX ;;
    MULT.RC.VE {{ right }} {{ cr.up }} 0 LR14 {{ cr.mask }}.L {{ q }} ; ACC.MAX
{%- endmacro %}
{% macro load(slot) -%}
LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ slot }} ; INC LR1 1
{%- endmacro %}
{% macro save() -%}
ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.pooled }} LR2
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ; DEC LR1 1 ; DEC LR13 1 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR4 CR0 ;;
    INC LR8 127 ; INC LR9 128 ; INC LR10 129 ;;
    INC LR11 127 ; INC LR12 128 ; INC LR4 129 ;;
    INC LR11 128 ; INC LR12 128 ; INC LR4 128 ;;
    DEC LR14 1 ;;
channel:
    {# Pool all columns of each height window together, then spill one row. #}
    SET LR2 CR0 ; SET LR7 CR1 ; {{ load('LR9') }} ;;
    {{ row('LR8', 'LR9', 'LR10', true, load('LR12')) }} ;;
    {{ row('LR11', 'LR12', 'LR4', false) }} ; {{ save() }} ;;
pool_y:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    {{ row('LR14', 'LR0', 'LR7', true, load('LR9')) }} ;;
    {{ row('LR8', 'LR9', 'LR10', false, load('LR12')) }} ;;
    {{ row('LR11', 'LR12', 'LR4', false) }} ; {{ save() }} ; BLT.S LR2 {{ cr.mask }}.H pool_y ;;

    {# Decimate and transpose directly from the pooled rows without re-quantizing tiles. #}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR7 {{ cr.mask }}.H ;;
    DEC LR7 3 ;;
column:
    SET LR6 LR14 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.pooled }} ;;
{% if out0_d2 > 2 %}
gather:
    MULT.EE LR3 {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.pooled }} ; INC LR6 1 ; INC LR2 1 ; BLT.S LR6 LR7 gather ;;
{% endif %}
    MULT.EE LR3 {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.pooled }} ; INC LR6 1 ; INC LR13 1 ; INC LR2 1 ;;
    MULT.EE LR3 {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR3 2 ; BLT.S LR5 {{ cr.rows }}.H column ;;
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }}.L channel ;;
    HALT ;;
