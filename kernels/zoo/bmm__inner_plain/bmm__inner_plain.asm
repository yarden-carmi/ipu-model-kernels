{# Compute vector rows in scratch, then gather their columns into output rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR0 ;;
row:
    SET LR7 CR0 ;;
tile:
    SET LR6 LR1 ; SET LR8 CR0 ;;
    ADD LR6 LR6 LR7 ;;
    SET LR11 CR0 ; SET LR12 LR5 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR10 ;;
    MULT.RC.VE LR10 LR11 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR6 LR6 {{ cr.ntiles }} ; INC LR8 1 ;;
kloop:
    BEQ LR8 {{ cr.kr }} kdone ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR10 ;;
    {% if k > 128 %}
    BNE LR11 LR14 notboundary ;;
    SET LR11 CR0 ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
notboundary:
    {% endif %}
    MULT.RC.VE LR10 LR11 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR6 LR6 {{ cr.ntiles }} ; INC LR8 1 ; B kloop ;;
kdone:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.packed }} LR2 ; INC LR7 1 ;;
    INC LR2 1 ;;
    BLT.S LR7 {{ cr.ntiles }} tile ;;
    ADD LR5 LR5 {{ cr.krows }} ; INC LR4 1 ; BLT.S LR4 {{ cr.mr }} row ;;
    SET LR0 LR5 ; SET LR1 LR6 ; INC LR3 1 ; BLT.S LR3 LR15 batch ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
g_batch:
    SET LR5 CR0 ; SET LR6 LR0 ; SET LR4 CR0 ;;
g_col:
    SET LR7 LR6 ; SET LR8 CR0 ;;
g_row:
    LD.MULT R0 LR7 {{ cr.packed }} ;;
    MULT.EE LR4 CR1 0 LR9 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; ADD LR7 LR7 {{ cr.ntiles }} ;;
    INC LR8 1 ; BLT.S LR8 {{ cr.mr }} g_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR5 1 ; INC LR4 1 ; BLT.S LR5 {{ cr.nr }} g_col ;;
    SET LR0 LR7 ; INC LR3 1 ; BLT.S LR3 LR15 g_batch ;;
    HALT ;;
