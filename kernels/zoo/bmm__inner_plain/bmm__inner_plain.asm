    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ;;
group:
    SET LR4 CR0 ; ADD LR5 LR12 {{ cr.start }} ;;
head:
    SET LR6 CR0 ;;
row:
    BEQ LR15 CR1 fast_row ;;
    SET LR7 CR0 ;;
tile:
    SET LR8 CR0 ;;
col:
    SET LR9 LR2 ; SET LR10 LR5 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    BEQ LR15 CR1 first_last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.outds }}.L ; INC LR9 1 ; INC LR10 1 ; INC LR11 2 ;;
    B more ;;
first_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.H ; B next_col ;;
more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR11 1 ; BEQ LR11 LR15 more_last_load ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.outds }}.L ; INC LR9 1 ; INC LR10 1 ; B more ;;
more_last_load:
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
more_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.ktail }}.H ;;
next_col:
    ADD LR5 LR5 {{ cr.bstride }} ; INC LR8 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.n }} last_tile ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR8 LR11 col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
row_done:
    INC LR1 1 ; SUB LR5 LR5 {{ cr.headstep }} ; ADD LR2 LR2 {{ cr.astride }} ;;
    INC LR6 1 ;; 
    BLT.S LR6 LR13 row ;;
    ADD LR5 LR5 {{ cr.headstep }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.heads }} head ;;
    ADD LR12 LR12 LR14 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
fast_row:
    SET LR7 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
fast_tile:
    SET LR8 CR0 ;;
fast_col:
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.H ; ADD LR5 LR5 {{ cr.bstride }} ; INC LR7 1 ;;
    INC LR8 1 ; BEQ LR7 {{ cr.n }} fast_last ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR8 LR11 fast_col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B fast_tile ;;
fast_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B row_done ;;
