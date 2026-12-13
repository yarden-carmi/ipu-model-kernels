    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.groups }} ; SET LR10 CR0 ;;
    DEC LR3 1 ; DEC LR2 1 ;;
    INC LR10 124 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
    INC LR11 128 ;;
    INC LR11 128 ; SET LR12 LR11 ;;
    INC LR12 64 ;;
group:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR5 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
tile:
    SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR12 ; INC LR2 1 ;;
pair:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR12 ; INC LR2 1 ; BLT.S LR7 LR10 pair ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR7 1 ; INC LR3 1 ; INC LR5 128 ; BLT.S LR5 LR13 tile ;;
    INC LR1 1 ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
