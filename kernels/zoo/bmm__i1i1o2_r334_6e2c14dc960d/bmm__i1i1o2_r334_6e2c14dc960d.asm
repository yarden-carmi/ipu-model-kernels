    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR3 {{ cr.heads }}.H ;;
group:
    SET LR4 {{ cr.heads }}.L ;;
head:
    SET LR6 LR1 ; SET LR7 {{ cr.sizes }}.H ; SET LR5 CR0 ;;
column:
    SET LR8 CR0 ; SET LR9 {{ cr.sizes }}.L ;;
tile:
    ADD LR10 LR0 LR8 ; SET LR11 LR6 ; SET LR12 CR0 ;;
    SUB LR10 LR10 {{ cr.strides }}.L ; SUB LR11 LR11 {{ cr.strides }}.H ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR15 ; ADD LR10 LR10 {{ cr.strides }}.L ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR11 LR11 {{ cr.strides }}.H ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR15 ; ADD LR10 LR10 {{ cr.strides }}.L ;;
    SET LR13 CR0 ;;
    INC LR13 61 ;;
key:
    LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR11 LR11 {{ cr.strides }}.H ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR15 ; ADD LR10 LR10 {{ cr.strides }}.L ; INC LR12 1 ; BLT.S LR12 LR13 key ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR11 LR11 {{ cr.strides }}.H ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BLE.S LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    NOP ;;
    INC LR2 1 ; INC LR8 1 ; DEC LR9 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    NOP ;;
    INC LR2 1 ; INC LR5 1 ; DEC LR7 1 ; BLE.S LR7 CR1 next_head ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BLT.S LR5 LR13 column ;;
    SET LR5 CR0 ; INC LR6 1 ; B column ;;
next_head:
    ADD LR0 LR0 {{ cr.headstep }} ; ADD LR1 LR1 {{ cr.bstep }} ; DEC LR4 1 ; BGT.S LR4 CR1 head ;;
    ADD LR0 LR0 {{ cr.agap }} ; ADD LR1 LR1 {{ cr.bgap }} ; DEC LR3 1 ; BGT.S LR3 CR1 group ;;
    HALT ;;
