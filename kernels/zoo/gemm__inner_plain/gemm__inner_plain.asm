{% set ds = cr.full ~ '.L' %}
{% macro add(q, first=false) -%}
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ; INC LR4 1 ; INC LR9 1{{ extra }} ;;
{% endmacro %}

    SET LR1 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR6 LR14 ; DEC LR12 1 ; SET LR11 CR0 ;;
    INC LR11 125 ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ;;
tile:
    LD.MULT R0 LR3 {{ cr.bias }} ; SET LR7 LR1 ; SET LR8 {{ cr.chunks }} ;;
    {{ add(cr.qf_bias, true) }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12{% if s0_k >= 128 %}{% if s0_k % 128 %} ; DEC LR8 1{% endif %} ; B lane{% endif %} ;;
{% if s0_k >= 128 %}
chunk:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12 ; INC LR7 1 ;;
lane:
    {{ mac(' ; BLT.S LR9 LR11 lane') }}
    {{ mac(' ; DEC LR8 1 ; BNE LR8 CR1 chunk') }}
{% endif %}
{% if s0_k % 128 %}
{% if s0_k >= 128 %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12 ; INC LR7 1 ;;
{% endif %}
{% for group in range((s0_k % 128 + 31) // 32) %}
{% for lane in range([32, s0_k % 128 - group * 32] | min) %}
    {{ mac() }}
{% endfor %}
{% endfor %}
{% endif %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    {{ add(cr.qf_in1) }} ; LD.MULT R0 LR2 {{ cr.addend }} ;;
    {{ add(cr.qf_addend) }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR2 1 ; INC LR5 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.tiles }} tile ;;
    ADD LR1 LR1 {{ cr.chunks }} ; DEC LR13 1 ;;
    BNE LR2 LR6 row ;;
    ADD LR10 LR5 LR15 ; ADD LR6 LR6 LR14 ;;
    BEQ LR5 LR10 matrix_end ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_addend }}.L ; ACC.ADD.FIRST ; DEC LR5 1 ; DEC LR10 2 ;;
pad:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; BLT.S LR5 LR10 pad ;;
    INC LR5 1 ;;
matrix_end:
    BNE LR13 CR0 row ;;
done:
    HALT ;;
