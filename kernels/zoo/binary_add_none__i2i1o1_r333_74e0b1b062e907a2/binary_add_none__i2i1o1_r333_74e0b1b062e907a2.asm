    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 127 ; DEC LR2 1 ;;
row:
    SET LR6 CR0 ; SET LR7 LR5 ; INC LR3 1 ;;
    INC LR7 1 ;;
    BLT.S LR3 {{ cr.blocks }} gather_start ;;
    SET LR7 {{ cr.last }} ;;
gather_start:
    DEC LR6 1 ; DEC LR7 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather:
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.single }}.L ; INC LR6 1 ; INC LR2 1 ;;
    BLT.S LR2 LR5 no_wrap ;;
    SET LR2 CR0 ; INC LR1 1 ;;
    DEC LR2 1 ;;
    BEQ LR6 LR7 gathered ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
no_wrap:
    BLT.S LR6 LR7 gather ;;
gathered:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BLT.S LR3 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    SET LR3 CR0 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.rows }} row ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B row ;;
