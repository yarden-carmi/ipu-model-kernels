    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR14 CR0 ;;
batch:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR4 {{ cr.n }} ;;
tile:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    INC LR6 127 ; DEC LR8 1 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR14 ;;
loop:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.L ; INC LR8 1 ; INC LR1 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR14 ; BGT.S LR6 CR1 loop ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.L ; INC LR8 1 ; DEC LR4 128 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; BGT.S LR4 CR0 next_tile ;;
    INC LR2 1 ; INC LR0 1 ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
next_tile:
    INC LR2 1 ; B tile ;;
