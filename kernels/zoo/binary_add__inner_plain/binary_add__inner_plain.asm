    SET LR1 CR0 ; SET LR0 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; INC LR3 127 ; DEC LR4 1 ;;
add:
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 2 ; INC LR3 1 ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR2 1 ; BLT.S LR2 {{ cr.last }} add ;;
    LD.MULT R0 LR1 {{ cr.in2 }} ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR4 2 ; DEC LR2 1 ;;
copy:
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR2 1 ; INC LR4 2 ; BLT.S LR2 {{ cr.copy_last }} copy ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.endrow }} row ;;
    HALT ;;
