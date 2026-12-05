    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.sizes }}.L ; SET LR15 CR0 ;;
    INC LR15 127 ; DEC LR3 1 ;;
head:
    SET LR5 {{ cr.sizes }}.H ;;
column:
    SET LR6 {{ cr.mt }} ; SET LR11 CR0 ;;
tile:
    ADD LR7 LR1 LR11 ; SET LR12 LR2 ; SET LR8 {{ cr.k }} ;;
    SET LR9 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR7 LR7 {{ cr.step }} ; DEC LR8 1 ;;
    BEQ LR8 CR0 store ;;
reduce:
    BLT.S LR9 LR15 load_a ;;
    SET LR9 CR0 ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    DEC LR9 1 ;;
load_a:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR7 {{ cr.step }} ; DEC LR8 1 ; INC LR9 1 ; BGT.S LR8 CR1 reduce ;;
store:
    BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR11 1 ; DEC LR6 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.kt }} ; DEC LR5 1 ; BGT.S LR5 CR1 column ;;
    ADD LR1 LR1 {{ cr.mt }} ; DEC LR4 1 ; BGT.S LR4 CR1 head ;;
    HALT ;;
