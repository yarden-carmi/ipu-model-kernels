    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
head:
    SET LR1 LR12 ; SET LR3 CR0 ;;
row:
    SET LR4 CR0 ;;
tile:
    SET LR5 LR1 ; ADD LR6 LR2 LR4 ; SET LR7 {{ cr.k }} ;;
    # For a single output tile, avoid activating padding lanes in the clear.
    BNE {{ cr.tiles }} CR1 clear_full ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B chunk ;;
clear_full:
    MULT.VE LR0 CR0 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    SET LR8 LR7 ; SET LR14 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR5 1 ; DEC LR14 1 ; BLE.S LR8 LR15 ready ;;
    SET LR8 LR15 ;;
ready:
    SUB LR7 LR7 LR8 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    BLE.S LR8 CR1 last ;;
    DEC LR8 1 ;;
    BLE.S LR8 CR1 penultimate ;;
    DEC LR8 1 ;;
reduce:
    MULT.RC.VE LR0 LR14 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR14 1 ; DEC LR8 1 ; ADD LR6 LR6 {{ cr.bstep }} ; BGT.S LR8 CR1 reduce ;;
penultimate:
    MULT.RC.VE LR0 LR14 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR14 1 ; ADD LR6 LR6 {{ cr.bstep }} ;;
last:
    MULT.RC.VE LR0 LR14 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR14 1 ; ADD LR6 LR6 {{ cr.bstep }} ;;
    BNE LR7 CR0 chunk ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.astride }} ;;
    INC LR10 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR11 1 ; ADD LR12 LR12 {{ cr.askip }} ;;
    BLT.S LR11 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
