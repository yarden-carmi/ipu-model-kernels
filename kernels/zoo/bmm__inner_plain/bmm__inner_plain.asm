    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.s0_b }} ; SET LR6 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; INC LR6 64 ;;
    INC LR9 124 ; INC LR10 128 ;;
batch:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR0 1 ; SET LR7 {{ cr.tiles }} ;;
tile:
    SET LR8 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR3 ;;
    DEC LR8 1 ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ;;
    MULT.RC.VV LR6 R0 0 LR3 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR3 ; INC LR1 1 ;;
cols:
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ;;
    MULT.RC.VV LR6 R0 0 LR3 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR3 ; INC LR1 1 ; BLT.S LR8 LR9 cols ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ;;
    MULT.RC.VV LR6 R0 0 LR3 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.query }} LR3 ; DEC LR7 1 ;;
    LD.MULT R1 LR3 {{ cr.query }} ;;
    MULT.VE LR10 {{ cr.scale }} 0 LR3 {{ cr.widths }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BNE LR7 CR0 tile ;;
    DEC LR4 1 ; BNE LR4 CR1 batch ;;
    HALT ;;
