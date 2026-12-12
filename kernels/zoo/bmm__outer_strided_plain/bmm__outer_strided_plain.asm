{# Traverse the first operand by feature rows and select the query lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR6 CR0 ; SET LR9 {{ cr.k }} ;;
tile:
    SET LR7 LR1 ; SET LR8 LR6 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ;;
    BEQ LR9 CR0 store ;;
inner:
    ADD LR7 LR7 {{ cr.arows }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    ADD LR8 LR8 {{ cr.tiles }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BNE LR9 CR1 inner ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR3 1 ; INC LR2 1 ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S LR2 LR10 row_check ;;
    SET LR2 CR0 ; INC LR1 1 ;;
row_check:
    BLT.S LR3 {{ cr.m }} row ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR9 {{ cr.k }} ; B tile ;;
