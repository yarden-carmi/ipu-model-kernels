    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.heads }} ; SET LR14 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ;;
head:
    SET LR5 {{ cr.rows }} ;;
row:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SUB LR6 LR2 {{ cr.stride }} ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; ADD LR6 LR6 {{ cr.stride }} ; DEC LR7 1 ;;
    MULT.RC.VE LR3 LR7 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR7 1 ;;
reduce:
    MULT.RC.VE LR3 LR7 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR7 1 ; BLT.S LR7 {{ cr.last }} reduce ;;
    MULT.RC.VE LR3 LR7 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR7 1 ; INC LR0 1 ;;
    DEC LR5 1 ; BGT.S LR5 CR1 row ;;
    DEC LR4 1 ; BEQ LR4 CR1 done ;;
    INC LR3 64 ; BLT.S LR3 {{ cr.full }} head ;;
    SET LR3 CR0 ; INC LR2 1 ; B head ;;
done:
    HALT ;;
