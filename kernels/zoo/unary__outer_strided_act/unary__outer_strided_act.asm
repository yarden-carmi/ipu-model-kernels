{# For each output row, gather a fixed input lane across 128 input rows.
   The input row stride is the number of chunks along input axis 1. #}
{% macro gather() %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; INC LR6 1 ; AGG.SUM.FIRST LR6 {{ cr.single }}.L
{% endmacro %}

    SET LR2 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR3 LR9 ; SET LR5 CR0 ; SET LR11 CR0 ;;
x:
    SET LR4 LR3 ; SET LR8 CR0 ;;
chunk:
    SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather_row:
    {{ gather() }} ; ADD LR4 LR4 {{ cr.in_chunks }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR6 {{ cr.gather_stop }} gather_row ;;
    {{ gather() }} ; ADD LR4 LR4 {{ cr.in_chunks }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.last_chunk }} chunk ;;
    INC.MODP2 LR5 {{ cr.one }} 7 ; INC LR11 1 ; BGE.S LR11 {{ cr.last_x }} next_batch ;;
    BNE LR5 CR0 x ;;
    INC LR3 1 ; BEQ LR0 CR0 x ;;
next_batch:
    ADD LR9 LR9 {{ cr.batch_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.last_batch }} batch ;;
    HALT ;;
