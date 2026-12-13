{# Each query feature is a vector of M positions, and each key column
   supplies all K scalars from one resident row. #}
{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR6 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ;;
    DEC LR3 1 ;;
head:
    SET LR9 {{ cr.s0_n }} ;;
column:
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR7 LR1 ; SET LR8 CR0 ;;
tile:
    SET LR6 CR0 ; SET LR5 LR7 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    DEC LR6 1 ;;
{% if s0_k > 1 %}
    {{ mac(true) }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.astep }} ; INC LR6 1 ;;
{% if s0_k > 2 %}
reduce:
    {{ mac() }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.astep }} ; INC LR6 1 ; BLT.S LR6 {{ cr.klast }} reduce ;;
{% endif %}
{% endif %}
    {{ mac(s0_k == 1) }} ; INC LR6 1 ; LD.MULT.CYCLIC LR10 {{ cr.bias }} LR0 ;;
{% if out0_d2 > 128 %}
    INC LR8 1 ; BEQ LR8 {{ cr.tiles }} tail ;;
    {{ store('CR15.L') }} ; INC LR10 1 ; B tile ;;
tail:
{% endif %}
    {{ store(cr.tail ~ '.L') }} ; INC LR10 1 ;;
    INC LR2 1 ; DEC LR9 1 ; BNE LR9 CR1 column ;;
    ADD LR1 LR1 LR11 ; DEC LR12 1 ; BNE LR12 CR1 head ;;
    HALT ;;
