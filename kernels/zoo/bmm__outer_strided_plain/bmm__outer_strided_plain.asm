    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.heads }}.L ;;
    DEC LR3 1 ;;
head:
    SET LR7 {{ cr.sizes }}.L ; SET LR8 CR0 ; SET LR9 LR1 ;;
row:
    SET LR10 {{ cr.sizes }}.H ; SET LR11 LR2 ;;
tile:
    SET LR12 LR9 ; SET LR13 LR11 ; SET LR14 {{ cr.heads }}.H ;;
    SUB LR12 LR12 {{ cr.strides }}.L ; SUB LR13 LR13 {{ cr.strides }}.H ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR0 ; ADD LR13 LR13 {{ cr.strides }}.H ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR14 1 ; BEQ LR14 CR1 store ;;
reduce:
    LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR0 ; ADD LR13 LR13 {{ cr.strides }}.H ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR14 1 ; BGT.S LR14 CR1 reduce ;;
store:
    BEQ LR10 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR11 1 ; DEC LR10 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC.MODP2 LR8 CR1 7 ; DEC LR7 1 ; BEQ LR7 CR1 next_head ;;
    BNE LR8 CR0 row ;;
    INC LR9 1 ; B row ;;
next_head:
    ADD LR1 LR1 {{ cr.headsteps }}.L ; ADD LR2 LR2 {{ cr.headsteps }}.H ; DEC LR4 1 ; BGT.S LR4 CR1 head ;;
    HALT ;;
