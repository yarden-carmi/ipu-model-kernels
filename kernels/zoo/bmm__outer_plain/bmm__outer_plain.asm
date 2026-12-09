    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ;;
group:
    SET LR4 CR0 ; SET LR5 {{ cr.start }} ;;
head:
    SET LR6 CR0 ;;
col:
    SET LR7 CR0 ;;
tile:
    SET LR8 LR2 ; SET LR9 LR5 ; SET LR10 LR3 ;;
    ADD LR8 LR8 LR7 ; SET LR11 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.mtiles }} ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
inner:
    ADD LR10 LR10 LR14 ;;
    BLT.S LR10 {{ cr.groups }}.H ready ;;
    SUB LR10 LR10 {{ cr.groups }}.H ; INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
ready:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.mtiles }} ; DEC LR11 1 ; BNE LR11 CR1 inner ;;
store:
    INC LR7 1 ;;
    BEQ LR7 {{ cr.mtiles }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
    INC LR1 1 ;;
    BLT.S LR7 {{ cr.mtiles }} tile ;;
    ADD LR5 LR5 {{ cr.btiles }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.n }} col ;;
    ADD LR2 LR2 {{ cr.astep }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.heads }} head ;;
    INC LR3 1 ; INC LR12 1 ;;
group_check:
    BLT.S LR12 {{ cr.groups }}.L group ;;
    HALT ;;
