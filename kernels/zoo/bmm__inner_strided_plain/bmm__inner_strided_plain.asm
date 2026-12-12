    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    BNE LR10 CR1 row ;;
    BGT.S {{cr.n}} {{cr.limit}} row ;;
fast_row:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 {{cr.n}} ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    DEC LR6 1 ; DEC LR8 1 ; LD.MULT R0 LR7 {{cr.in1}} ;;
    BEQ LR8 CR0 fast_last ;;
fast_column:
    MULT.RC.VV LR0 R0 0 LR0 {{cr.bgap}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.bgap}}.L ; INC LR6 1 ; ADD LR7 LR7 LR14 ; LD.MULT R0 LR7 {{cr.in1}} ; BLT.S LR6 LR8 fast_column ;;
fast_last:
    MULT.RC.VV LR0 R0 0 LR0 {{cr.bgap}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.bgap}}.L ; INC LR6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{cr.dsfull}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; ADD LR1 LR1 {{cr.arows}} ; INC LR3 1 ;;
    INC LR2 1 ; BLT.S LR3 {{cr.m}} fast_row ;;
    HALT ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ;;
tile:
    SET LR6 CR0 ; SET LR7 LR5 ;;
column:
    SET LR8 LR1 ; SET LR9 LR7 ; SET LR11 LR10 ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.in1}} ; DEC LR11 1 ;;
    BEQ LR11 CR0 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.dsfull}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.dsfull}}.L ; INC LR8 1 ; INC LR9 1 ;;
more:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.in1}} ; DEC LR11 1 ;;
    BEQ LR11 CR0 last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.dsfull}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.dsfull}}.L ; INC LR8 1 ; INC LR9 1 ; B more ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{cr.bgap}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.bgap}}.L ; B next ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{cr.bgap}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.bgap}}.L ;;
next:
    INC LR6 1 ; ADD LR7 LR7 LR14 ; INC LR4 1 ;;
    BEQ LR4 {{cr.n}} store_tail ;;
    BLT.S LR6 {{cr.limit}} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{cr.dsfull}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR5 LR7 ;;
    INC LR2 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{cr.dsfull}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; ADD LR1 LR1 {{cr.arows}} ; INC LR3 1 ;;
    INC LR2 1 ;;
    BLT.S LR3 {{cr.m}} row ;;
    HALT ;;
