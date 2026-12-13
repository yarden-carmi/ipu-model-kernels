{# Each accumulator is one output column. The packed RHS row supplies
   both adjacent columns; the LHS streams vectors of query positions. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.tile }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro load_a() -%}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1
{%- endmacro %}
{% macro column(tag, start) %}
    SET LR1 LR2 ; SET LR4 {{ start }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ mac(true) }} ; {{ load_a() }} ;;
{{ tag }}:
    {{ mac() }} ; {{ load_a() }} ; INC LR4 1 ; BLT.S LR1 LR3 {{ tag }} ;;
    {{ mac() }} ; INC LR4 1 ; LD.MULT.CYCLIC LR7 {{ cr.bias }} LR9 ; SET LR10 LR7 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.tile }}.L {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tile }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; ADD LR7 LR7 {{ cr.out0_d1 }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 64 ;;
    ADD LR9 LR9 LR9 ;;
head:
    ADD LR3 LR2 {{ cr.k_penultimate }} ; ADD LR6 LR5 {{ cr.pairs }} ; SET LR7 LR8 ;;
pair:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    {{ column('even_mac', 'CR0') }}
    {{ column('odd_mac', cr.s0_k) }}
    INC LR5 1 ;;
    BLT.S LR5 LR6 pair ;;
    ADD LR2 LR2 {{ cr.s0_k }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.out0_d1 }} head ;;
    HALT ;;
