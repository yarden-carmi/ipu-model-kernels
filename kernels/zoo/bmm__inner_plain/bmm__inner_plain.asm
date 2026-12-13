{# Stream pairs of packed RHS rows, broadcasting their query elements.
   Preserve a residual for the required output-layout transpose. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 {{ cr.groups }} ; SET LR12 CR0 ;;
    SET LR9 CR0 ; SET LR13 CR0 ;;
    INC LR13 64 ;;
batch:
    SET LR5 LR12 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    DEC LR4 1 ;;
row:
    SET LR6 LR1 ; SET LR11 {{ cr.achunks }} ; SET LR7 CR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR9 ;;
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
    MULT.RC.VE LR13 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR9 ;;
    SET LR8 CR0 ;;
    INC LR8 62 ;;
pair:
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR13 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 pair ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR9 ;;
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR13 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
    INC LR5 1 ; SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR7 1 ; INC LR8 63 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR9 ;;
    B pair ;;
store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR4 ; INC LR4 1 ; INC LR10 1 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ; ADD LR8 LR4 {{ cr.m }} ;;
    MULT.VE LR9 CR1 0 LR9 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR8 ;;
    INC LR5 1 ; BLT.S LR10 {{ cr.m }} next_row ;;
    SET LR6 CR0 ; SET LR10 {{ cr.n }} ;;
transpose_col:
    SET LR4 CR0 ; SET LR7 CR0 ; SET LR11 {{ cr.m }} ;;
    DEC LR7 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
transpose_row:
    MULT.EE LR6 CR1 0 LR9 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.transpose_ds }}.L ; ADD LR8 LR4 {{ cr.m }} ; INC LR7 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.EE LR6 CR1 0 LR9 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR7 {{ cr.transpose_ds }}.L ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 transpose_row ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR6 1 ; DEC LR10 1 ; BNE LR10 CR1 transpose_col ;;
    ADD LR12 LR12 {{ cr.ahead }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
next_row:
    B row ;;
