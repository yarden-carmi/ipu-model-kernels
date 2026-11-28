    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SUB LR1 LR1 CR1 ;;
column:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    SUB LR4 LR4 CR1 ;;
scale:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
channel:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BEQ LR2 {{ cr.inner }} next_column ;;
    BLT.S LR4 {{ cr.block_last }} channel ;;
    SET LR4 CR0 ; INC LR5 1 ;;
    SUB LR4 LR4 CR1 ; B scale ;;
next_column:
    SET LR2 CR0 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.width }} column ;;
    HALT ;;
