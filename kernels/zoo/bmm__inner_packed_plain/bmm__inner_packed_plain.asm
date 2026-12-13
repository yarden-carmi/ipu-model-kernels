{# Stream pairs of packed RHS rows, broadcasting their query elements. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 {{ cr.groups }} ; SET LR12 CR0 ;;
    SET LR9 CR0 ; SET LR13 CR0 ;;
    INC LR13 64 ;;
batch:
    SET LR5 LR12 ; SET LR4 CR0 ; SET LR10 CR0 ;;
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
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ; INC LR10 1 ;;
    INC LR5 1 ; BLT.S LR4 {{ cr.m }} next_row ;;
    ADD LR12 LR12 {{ cr.ahead }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
next_row:
    SET LR14 CR0 ;;
    INC LR14 9 ;;
    BLT.S LR10 LR14 row ;;
    SET LR10 CR0 ; INC LR5 4 ; B row ;;
