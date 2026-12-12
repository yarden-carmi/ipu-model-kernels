{# Reuse the cyclic query row, reducing each contiguous RHS column into its output lane. #}
{% macro dot() -%}
    MULT.RC.VV LR1 R0 0 LR15 {{ cr.dot_store }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.dot_store }}.L ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
load_query:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ;;
query:
    SET LR5 LR2 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.bias }} LR8 ;;
    MULT.RC.VE LR8 CR1 0 LR15 {{ cr.dot_store }}.H {{ cr.qf_bias }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
column:
    BEQ LR6 {{ cr.last_col }} last_dot ;;
    {{ dot() }} ;;
    INC LR5 1 ; INC LR6 1 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ; B column ;;
last_dot:
    {{ dot() }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dot_store }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.s0_k }} ;;
    BEQ LR4 {{ cr.rows }} done ;;
    BLT.S LR3 {{ cr.s0_m }} next_query ;;
    SET LR3 CR0 ; SET LR2 LR5 ;;
    INC LR2 1 ;;
next_query:
    BLT.S LR1 LR8 query ;;
    SUB LR1 LR1 LR8 ; INC LR0 1 ; B load_query ;;
done:
    HALT ;;
