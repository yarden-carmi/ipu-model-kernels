    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR5 {{ cr.heads }}.L ;;
head:
    SET LR6 CR0 ;;
column:
    SET LR7 LR1 ; ADD LR8 LR1 {{ cr.offset }} ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ; INC LR7 1 ; INC LR8 1 ;;
reduce:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; INC LR7 1 ; INC LR8 1 ; BLT.S LR9 {{ cr.limit }}.L reduce ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.limit }}.H column ;;
    ADD LR1 LR1 {{ cr.heads }}.H ; DEC LR5 1 ; BGT.S LR5 CR1 head ;;
    HALT ;;
