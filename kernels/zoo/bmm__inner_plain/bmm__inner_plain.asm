{# Each RHS row is a dot product; aggregate into the output column's lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; DEC LR13 1 ;;
batch:
    SET LR4 {{ cr.m }} ; SET LR5 LR2 ;;
row:
    SET LR6 {{ cr.n }} ; SET LR7 LR5 ; SET LR8 CR0 ;;
column:
    SET LR9 LR1 ; SET LR10 LR7 ; SET LR11 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; BEQ LR11 CR1 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.L ; INC LR9 1 ; INC LR10 1 ; DEC LR11 1 ;;
    B more ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dot }}.L ; B next_col ;;
more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; BEQ LR11 CR1 more_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.ds }}.L ; INC LR9 1 ; INC LR10 1 ; DEC LR11 1 ;;
    B more ;;
more_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.dot }}.L ;;
next_col:
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR8 1 ; DEC LR6 1 ;;
    BEQ LR6 CR0 final_store ;;
    BLT.S LR8 LR15 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR8 CR0 ; B column ;;
final_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR4 1 ;;
    BNE LR4 CR0 row ;;
    ADD LR2 LR2 {{ cr.bstep }} ; DEC LR3 1 ;;
    BNE LR3 CR0 batch ;;
    HALT ;;
