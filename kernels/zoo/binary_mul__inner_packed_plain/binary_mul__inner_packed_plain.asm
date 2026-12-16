{% macro act() %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% endmacro %}
    # in0 rows in memory order (batch, row d2, chan d1), one 128-lane row each; out0 has the same order.
    # in1 row d2 sits in R0 for the whole channel loop (broadcast over d1).
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR1 CR0 ; SET LR11 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR12 CR0 ;;
chan:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ act() }}{{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.chans }} chan ; INC LR0 1 ;;
    INC LR1 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.rows }} row ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.batches }} batch ;;
    HALT ;;
