    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR2 ;;
    SET LR9 {{ cr.lanes }}.L ;;
column:
    SET LR6 CR0 ; SET LR7 LR5 ;;
group:
    SET LR8 CR0 ;;
gather:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.tail }}.H ; LD.MULT R1 LR7 {{ cr.in1 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.tail }}.H ; ADD LR7 LR7 {{ cr.width }} ;;
    INC LR8 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.lanes }}.H more ;;
    B store ;;
more:
    BLT.S LR8 {{ cr.lanes }}.L gather ;;
store:
    BLT.S LR8 {{ cr.lanes }}.L partial ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B stored ;;
partial:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
    INC LR1 1 ; BLT.S LR6 {{ cr.dim1 }} group ;;
    INC LR3 1 ; INC LR4 1 ; INC LR9 1 ;;
    BLT.S LR4 {{ cr.lanes }}.L no_wrap ;;
    SET LR4 CR0 ; SET LR9 {{ cr.lanes }}.L ; INC LR5 1 ;;
no_wrap:
    BLT.S LR3 {{ cr.dim2 }} column ;;
    ADD LR2 LR2 {{ cr.batchstep }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.dim0 }} batch ;;
    HALT ;;
