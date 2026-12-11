    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 {{ cr.keybase }}.L ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR3 {{ cr.keybase }}.H ;;
    SET LR14 CR0 ;;
    INC LR14 128 ; DEC LR4 1 ;;
pack_head:
    SET LR8 LR2 ; SET LR9 CR0 ;;
pack_row:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR4 ; ADD LR8 LR8 {{ cr.rowstep }} ; INC LR4 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.n }} pack_row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} pack_done ;;
    ADD LR3 LR3 {{ cr.k }} ;;
    BLT.S LR3 LR14 pack_head ;;
    DEC LR3 128 ; INC LR2 1 ; B pack_head ;;
pack_done:
    SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    SET LR2 CR0 ; INC LR14 128 ; SET LR15 CR0 ;;
    INC LR15 126 ; DEC LR4 1 ; SET LR11 {{ cr.n }} ;;
    DEC LR11 1 ;;
head:
    SET LR6 CR0 ; SET LR7 LR1 ;;
row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR8 LR2 ; SET LR9 CR0 ; SET LR10 CR0 ;;
tile:
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
    LD.MULT R0 LR8 {{ cr.packed }} ;;
column:
    BEQ LR9 LR11 last_column ; INC LR8 1 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.dotds }}.L ; LD.MULT R0 LR8 {{ cr.packed }} ; INC LR10 1 ; INC LR9 1 ; BLT.S LR10 LR15 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; B tile ;;
last_column:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.dotds }}.L ; INC LR10 1 ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; ADD LR7 LR7 {{ cr.rowstep }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR2 LR2 {{ cr.n }} ; ADD LR3 LR3 {{ cr.k }} ;;
    BLT.S LR3 LR14 head ;;
    DEC LR3 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
