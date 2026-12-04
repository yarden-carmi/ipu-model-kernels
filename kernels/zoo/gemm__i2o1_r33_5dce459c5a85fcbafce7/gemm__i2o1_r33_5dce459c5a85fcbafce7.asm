{# Keep both weight planes resident while sweeping the output tile. Each
   multiply reduces the full K row into the position's accumulator lane. #}
{% macro product(slot) -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro tile(name, ds, rows, full=false) %}
{{ name }}_tile:
{% if bias %}
    SET LR6 LR14 ; SET LR4 LR10 ; SET LR15 LR12 ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.b }} ; SET LR8 {{ cr.chunks }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR6 CR0 ;;
{% else %}
    SET LR4 LR10 ; SET LR15 LR12 ; SET LR8 {{ cr.chunks }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
{% endif %}
    INC LR6 {{ [rows - 2, 0] | max }} ;;
{{ name }}_chunk:
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 LR15 ; SET LR2 CR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR3 1 ; DEC LR2 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR15 1 ; DEC LR8 1 ;;
{% if rows > 1 %}
{{ name }}_position:
    {{ product('LR0') }} ; INC LR2 1 ;;
    {{ product('LR1') }} ; ADD LR3 LR3 {{ cr.istep }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 LR6 {{ name }}_position ;;
{% endif %}
    {{ product('LR0') }} ; INC LR2 1 ;;
    {{ product('LR1') }} ; BNE LR8 CR0 {{ name }}_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR12 LR3 {{ cr.istep }} ;;
    SUB LR12 LR12 {{ cr.chunks }}{% if full %} ; DEC LR13 128{% endif %} ;;
{% if full %}
    BLT.S LR1 LR13 {{ name }}_tile ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; DEC LR5 1 ; SET LR9 {{ cr.out0_d0 }} ;;
    SET LR7 LR5 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.n }} ; SET LR14 CR0 ;;
    DEC LR10 1 ; DEC LR14 1 ; DEC LR9 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ; DEC LR11 1 ;;
{% if out0_d1 > 128 %}
    {{ tile('full', cr.full, 128, true) }}
{% endif %}
    {{ tile('tail', cr.tail, (out0_d1 - 1) % 128 + 1) }}
    SET LR10 LR4 ; INC LR14 2 ; BNE LR11 CR0 feature ;;
    SET LR5 LR12 ; BNE LR9 CR0 batch ;;
    HALT ;;
