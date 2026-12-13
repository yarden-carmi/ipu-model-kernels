{# Each A row is one K feature across M. Keep the RHS column in R0. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    DEC LR3 1 ;;
column:
    SET LR5 LR12 ; SET LR10 {{ cr.counts }}.H ; SET LR6 LR1 ;;
head:
    SET LR7 CR0 ; SET LR8 LR5 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    {{ mac(true) }} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
tap:
    {{ mac() }} ; INC LR7 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; BLT.S LR7 {{ cr.counts }}.L tap ;;
    {{ mac() }} ; INC LR7 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.bias }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR6 LR6 {{ cr.columns }}.H ; DEC LR10 1 ; INC LR8 1 ; BEQ LR10 CR1 next_column ;;
    SET LR5 LR8 ; B head ;;
next_column:
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.columns }}.L column ;;
{% if out0_d0 > 1 %}
    SET LR2 CR0 ; SUB LR1 LR6 {{ cr.columns }}.L ; INC LR13 1 ;;
    ADD LR12 LR12 {{ cr.a_batch }} ; BLT.S LR13 {{ cr.batches }} column ;;
{% endif %}
    HALT ;;
