    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR6 1 ; DEC LR7 1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
element:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR6 1 ; INC LR7 1 ; INC LR2 1 ; BLT.S LR6 {{ cr.limit }} element ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; INC LR7 1 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
