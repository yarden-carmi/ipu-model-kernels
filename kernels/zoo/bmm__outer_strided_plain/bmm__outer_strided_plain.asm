    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    SET LR4 {{ cr.heads }} ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; SUB LR13 LR13 {{ cr.tiles }} ;;
head:
    SET LR5 CR0 ; SET LR6 {{ cr.tiles }} ;;
tile:
    SET LR7 CR0 ; SET LR8 {{ cr.cols }} ;;
column:
    ADD LR9 LR1 LR5 ; ADD LR10 LR2 LR7 ; SET LR11 LR3 ;;
    SUB LR10 LR10 {{ cr.strides }}.H ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; ADD LR10 LR10 {{ cr.strides }}.H ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.strides }}.L ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; ADD LR10 LR10 {{ cr.strides }}.H ; SUB LR9 LR9 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.strides }}.L ; SET LR12 {{ lr.km2 }} ;;
    BEQ LR12 CR0 reduce_last ;;
reduce:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.in1 }} ; ADD LR10 LR10 {{ cr.strides }}.H ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.strides }}.L ; BLT.S CR0 LR12 reduce ;;
reduce_last:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ LR6 CR1 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; ADD LR13 LR13 {{ cr.tiles }} ; B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; ADD LR13 LR13 {{ cr.tiles }} ;;
stored:
    INC LR11 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 next_tile ;;
    INC LR3 1 ;;
    BLT.S LR3 LR14 column ;;
    SET LR3 CR0 ; INC LR7 1 ; B column ;;
next_tile:
    SET LR3 CR0 ; INC LR5 1 ; DEC LR6 1 ;;
    SUB LR13 LR13 {{ cr.rewind }} ; BLT.S CR0 LR6 tile ;;
    ADD LR13 LR13 {{ cr.rewind }} ; ADD LR1 LR1 {{ cr.headsteps }}.L ;;
    SUB LR13 LR13 {{ cr.tiles }} ;;
    INC LR13 1 ;;
    ADD LR2 LR2 {{ cr.headsteps }}.H ; DEC LR4 1 ;;
    BLT.S CR0 LR4 head ;;
    HALT ;;
