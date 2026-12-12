    SET LR2 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    DEC LR4 1 ;;
outer:
    SET LR9 CR0 ; SET LR1 CR0 ; SET LR3 LR2 ;;
channel:
    SET LR12 LR3 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    DEC LR14 1 ;;
width:
    LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR14 1 ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR14 {{ cr.masks }}.L ; ADD LR12 LR12 {{ cr.step }} ; INC LR6 1 ; BLT.S LR6 {{ cr.last_lane }}.H width ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR9 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.last_lane }}.L no_wrap ;;
    SET LR1 CR0 ; INC LR3 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.cb }}.L channel ;;
    ADD LR2 LR2 {{ cr.row_step }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.hw }}.H outer ;;
    HALT ;;
