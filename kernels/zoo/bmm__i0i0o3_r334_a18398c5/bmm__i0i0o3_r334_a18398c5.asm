    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
group:
    SET LR3 LR13 ;;
head:
    SET LR4 LR14 ; SET LR5 CR0 ; SET LR6 CR0 ;;
row:
    SET LR7 CR0 ; SET LR8 {{ cr.tiles }} ;;
tile:
    ADD LR9 LR0 LR6 ; ADD LR10 LR1 LR7 ; SET LR11 {{ cr.depth }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR11 1 ;;
    BLE.S LR11 CR0 store ;;
inner:
    ADD LR9 LR9 {{ cr.steps }}.L ; ADD LR10 LR10 {{ cr.steps }}.H ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BGT.S LR11 CR1 inner ;;
store:
    BLE.S LR8 CR1 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR7 1 ; DEC LR8 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lanes }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    INC LR5 1 ; DEC LR4 1 ;;
    BLE.S LR4 CR0 next_head ;;
    BLT.S LR5 {{ cr.lanes }}.L row ;;
    SET LR5 CR0 ; INC LR6 1 ; B row ;;
next_head:
    ADD LR0 LR0 {{ cr.head_step }}.L ; ADD LR1 LR1 {{ cr.head_step }}.H ; DEC LR3 1 ; BGT.S LR3 CR1 head ;;
    ADD LR0 LR0 {{ cr.gap0 }} ; ADD LR1 LR1 {{ cr.gap1 }} ; DEC LR12 1 ; BGT.S LR12 CR1 group ;;
    HALT ;;
