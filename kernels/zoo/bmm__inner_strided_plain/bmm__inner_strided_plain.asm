    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.b }} ; INC LR2 128 ;;
batch:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 {{ cr.n }} ; SET LR7 {{ cr.second }} ;;
tile:
    SET LR8 CR0 ;;
column:
    SET LR9 LR1 ; SET LR10 LR7 ; SET LR11 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR9 1 ; DEC LR11 1 ; BEQ LR11 CR1 first_last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dsfull }}.L ; INC LR10 1 ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR9 1 ; DEC LR11 1 ; BEQ LR11 CR1 last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.dsfull }}.L ; INC LR10 1 ; B reduce ;;
first_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dsfull }}.H ; B next ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.dsfull }}.H ;;
next:
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR8 1 ; DEC LR6 1 ; BEQ LR6 CR1 final_tile ;;
    BLT.S LR8 LR2 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
final_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    DEC LR4 1 ; BNE LR4 CR1 batch ;;
    HALT ;;
