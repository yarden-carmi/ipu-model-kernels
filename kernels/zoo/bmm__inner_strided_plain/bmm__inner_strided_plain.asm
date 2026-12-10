    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR1 ; SET LR14 CR0 ;;
    INC LR15 127 ;;
head:
    SET LR6 LR1 ; SET LR8 CR0 ;;
prepare:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR14 ;;
    MULT.RC.VE LR2 CR1 0 LR14 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.dot }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR8 ;;
    ADD LR6 LR6 {{ cr.step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.m1 }} prepare ;;
    SET LR3 LR0 ; SET LR4 CR0 ; SET LR5 {{ cr.offset }} ;;
    ADD LR5 LR5 LR1 ;;
column:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
row:
    MULT.RC.VV LR2 R0 0 LR14 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.dot }}.L ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR7 1 ; INC LR6 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.m1 }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.out0_d1 }} ; ADD LR5 LR5 {{ cr.step }} ; INC LR4 1 ; BLT.S LR4 {{ cr.n1 }} column ;;
    ADD LR2 LR2 {{ cr.k }} ; INC LR0 1 ; BEQ LR0 {{ cr.b1 }} done ;;
    BLT.S LR2 LR15 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
