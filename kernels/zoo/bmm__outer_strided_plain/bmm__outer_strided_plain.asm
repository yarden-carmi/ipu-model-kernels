    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.counts }}.L ; SET LR12 CR0 ;;
head:
    SET LR4 LR2 ; SET LR5 CR0 ; SET LR6 {{ cr.counts }}.H ;;
column:
    SET LR7 LR1 ; SET LR8 {{ cr.steps }}.L ; SET LR13 LR5 ;;
    LD.MULT R1 LR4 {{ cr.in1 }} ; INC LR13 128 ;;
chunk:
    SET LR9 LR7 ; SET LR10 LR4 ; SET LR11 {{ cr.k }}.L ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    MULT.RC.VE LR12 LR13 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ADD LR9 LR9 {{ cr.steps }}.L ; ADD LR10 LR10 {{ cr.steps }}.H ; DEC LR11 1 ; BEQ LR11 CR1 finish ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.RC.VE LR12 LR5 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;
    ADD LR9 LR9 {{ cr.steps }}.L ; ADD LR10 LR10 {{ cr.steps }}.H ; DEC LR11 1 ; BNE LR11 CR1 reduce ;;
finish:
    BEQ LR8 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR7 1 ; DEC LR8 1 ; B chunk ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    INC LR5 1 ; DEC LR6 1 ; BEQ LR6 CR1 next_head ;;
    BLT.S LR5 {{ cr.limit }}.L column ;;
    SET LR5 CR0 ; INC LR4 1 ; B column ;;
next_head:
    ADD LR1 LR1 {{ cr.headsteps }}.L ; ADD LR2 LR2 {{ cr.headsteps }}.H ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    HALT ;;
