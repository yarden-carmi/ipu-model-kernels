    SET LR15 {{ cr.heads }}.L ; SET LR1 CR0 ; SET LR2 {{ cr.startrow }} ;;
    SET LR3 {{ cr.startlane }} ; SET LR6 CR0 ; SET LR13 {{ cr.heads }}.H ;;
    SET LR14 CR0 ; SET LR0 CR0 ;;
head:
    SET LR4 {{ cr.counts }}.H ;;
column:
    SET LR5 CR0 ; SET LR12 {{ cr.sizes }}.L ;;
chunk:
    ADD LR7 LR1 LR5 ; SET LR8 LR2 ; SET LR9 {{ cr.counts }}.L ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    BEQ LR9 CR1 single ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.sizes }}.L ; ADD LR8 LR8 {{ cr.sizes }}.H ; DEC LR9 1 ;;
reduce:
    LD.MULT R0 LR8 {{ cr.in1 }} ; BEQ LR9 CR1 last_product ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.sizes }}.L ; ADD LR8 LR8 {{ cr.sizes }}.H ; DEC LR9 1 ; B reduce ;;
last_product:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B finish ;;
single:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
finish:
    BEQ LR12 CR1 last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; DEC LR12 1 ; B advance_chunk ;;
advance_chunk:
    INC LR6 1 ; B chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR3 1 ; DEC LR4 1 ;;
    INC LR6 1 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR3 LR11 col_ready ;;
    SET LR3 CR0 ; INC LR2 1 ;;
col_ready:
    BNE LR4 CR0 column ;;
    ADD LR1 LR1 {{ cr.astep }} ; DEC LR15 1 ; DEC LR13 1 ; BEQ LR15 CR1 done ;;
    BNE LR13 CR0 head ;;
    SET LR13 {{ cr.heads }}.H ; ADD LR14 LR14 {{ cr.groupstep }} ; SET LR3 {{ cr.startlane }} ;;
    ADD LR2 LR14 {{ cr.startrow }} ;;
    B head ;;
done:
    HALT ;;
