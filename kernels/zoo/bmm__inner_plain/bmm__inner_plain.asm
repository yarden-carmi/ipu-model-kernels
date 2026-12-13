    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; INC LR11 124 ; SET LR12 CR0 ;;
    INC LR12 64 ;;
batch:
    SET LR9 {{ cr.m }} ;;
row:
    SET LR3 LR1 ; SET LR4 LR7 ; SET LR5 {{ cr.nblocks }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR4 1 ;;
block:
    SET LR2 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
column:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.dot }}.L ; INC LR2 1 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.dot }}.L ; INC LR2 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BLT.S LR2 LR11 column ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.dot }}.L ; INC LR2 1 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.dot }}.L ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR5 1 ; BNE LR5 CR1 block ;;
    ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
