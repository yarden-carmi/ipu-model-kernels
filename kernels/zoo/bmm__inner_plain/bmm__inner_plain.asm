    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.sizes }}.H ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ; DEC LR2 1 ;;
head:
    SET LR4 {{ cr.sizes }}.L ;;
row:
    SET LR5 LR0 ; SET LR6 LR1 ; SET LR9 {{ cr.ksize }}.L ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    SET LR10 LR9 ; SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR5 1 ; DEC LR8 1 ; BLE.S LR10 LR15 ready ;;
    SET LR10 LR15 ;;
ready:
    SUB LR9 LR9 LR10 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ;;
    BLE.S LR10 CR1 last ;;
    DEC LR10 1 ;;
    BLE.S LR10 CR1 penultimate ;;
    DEC LR10 1 ;;
inner:
    MULT.RC.VE LR12 LR8 0 LR14 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; INC LR8 1 ; DEC LR10 1 ; ADD LR6 LR6 {{ cr.bstride }} ; BGT.S LR10 CR1 inner ;;
penultimate:
    MULT.RC.VE LR12 LR8 0 LR14 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; INC LR8 1 ; ADD LR6 LR6 {{ cr.bstride }} ;;
last:
    MULT.RC.VE LR12 LR8 0 LR14 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; ADD LR6 LR6 {{ cr.bstride }} ;;
    BNE LR9 CR0 chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR0 LR0 {{ cr.ksize }}.H ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    INC LR12 64 ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLT.S LR12 LR15 head ;;
    SET LR12 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
