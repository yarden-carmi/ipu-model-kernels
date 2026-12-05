    SET LR1 CR0 ; SET LR9 CR0 ; INC LR13 128 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR9 ; SET LR8 CR0 ;;
column:
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR3 CR0 ;;
chunk:
    SET LR2 CR0 ;;
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR10 LR7 ;;
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR3 1 ; ADD LR7 LR7 {{ cr.step }} ;;
    BLT.S LR7 LR13 no_wrap ;;
    DEC LR7 128 ; INC LR6 1 ;;
no_wrap:
    INC LR2 1 ; BEQ LR3 {{ cr.cols }} last ;;
    BLT.S LR2 LR13 gather ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B chunk ;;
last:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ADD LR4 LR4 {{ cr.crows }} ; ADD LR5 LR5 {{ cr.clanes }} ; INC LR8 1 ;;
    INC LR1 1 ; BLT.S LR5 LR13 col_ready ;;
    DEC LR5 128 ; INC LR4 1 ;;
col_ready:
    BLT.S LR8 {{ cr.depth }} column ;;
    INC LR9 1 ;;
    BLT.S LR9 LR15 batch ;;
    HALT ;;
