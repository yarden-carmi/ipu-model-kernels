    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.groups }} ; SET LR14 CR0 ;;
    INC LR14 64 ; SET LR12 CR1 ;;
    INC LR12 1 ; DEC LR3 1 ;;
group:
    SET LR5 {{ cr.m }} ; SET LR6 LR1 ;;
row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR7 LR2 ; SET LR8 {{ cr.n }} ;;
tile:
    SET LR9 CR0 ; SET LR10 LR8 ;;
    INC LR9 128 ; BLT.S LR8 LR9 short ;;
    SET LR10 LR9 ;;
short:
    SET LR11 CR0 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    DEC LR11 1 ; DEC LR10 2 ; BEQ LR10 LR12 pair_last ;;
pair:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.widths }}.H ; INC LR11 1 ; INC LR7 1 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.widths }}.H ; INC LR11 1 ; DEC LR10 2 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; BNE LR10 LR12 pair ;;
pair_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.widths }}.H ; INC LR11 1 ; INC LR7 1 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.widths }}.H ; INC LR11 1 ;;
tile_store:
    BLT.S LR9 LR8 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    ADD LR1 LR1 {{ cr.abatch }} ; ADD LR2 LR2 {{ cr.bbatch }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; DEC LR8 128 ; B tile ;;
