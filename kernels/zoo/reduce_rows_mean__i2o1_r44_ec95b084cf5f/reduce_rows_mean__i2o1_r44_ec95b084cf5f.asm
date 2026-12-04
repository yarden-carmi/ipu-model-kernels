{% set scale = cr.inv_fp32 if format == 'fp32' else cr.inv %}
{% macro sum_column() -%}
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.active }}.L
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
tile:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ;;
channel:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; BEQ CR0 {{ cr.columns }} last_column ;;
column:
    {{ sum_column() }} ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.column_limit }} column ;;
last_column:
    {{ sum_column() }} ; INC LR1 1 ;;
    BEQ LR1 {{ cr.input_rows }} tail ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.lanes }} channel ;;
    {{ store(cr.full) }} ;;
    INC LR3 1 ; BEQ LR0 CR0 tile ;;
tail:
    {{ store(cr.tail) }} ; HALT ;;
