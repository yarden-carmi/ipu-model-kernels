{# Two consecutive feature vectors occupy the two 64-lane halves. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR10 178 ; INC LR11 128 ; INC LR14 128 ;;
    SET LR15 CR0 ;;
    INC LR15 0 ;;
head:
    SET LR7 LR1 ; SET LR8 {{ cr.m }} ;;
row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR3 ; SET LR12 LR2 ; SET LR13 {{ cr.pairs }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR11 ;;
    MULT.RC.VE LR14 LR12 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 LR12 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ;;
    INC LR12 1 ; INC LR9 1 ; DEC LR13 1 ;;
    BEQ LR13 CR0 finish ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR11 ;;
    MULT.RC.VE LR14 LR12 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR10 LR12 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ;;
    INC LR12 1 ; INC LR9 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 reduce ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR7 LR7 {{ cr.arows }} ; DEC LR8 1 ; BNE LR8 CR1 next_row ;;
    INC LR4 1 ; ADD LR2 LR2 {{ cr.k }} ; ADD LR3 LR3 {{ cr.pairs }} ;;
    INC LR5 1 ;; 
    BEQ LR5 {{ cr.b }} done ;;
    BLT.S LR2 LR11 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
next_row:
    INC LR4 1 ; B row ;;
done:
    HALT ;;
