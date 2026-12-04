    SET LR0 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 128 ;;
    SUB LR11 LR9 {{ cr.step_lanes }} ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
element:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.step_rows }} ; INC LR3 1 ;;
    ADD LR2 LR2 {{ cr.step_lanes }} ; BLT.S LR2 LR11 no_carry ;;
    DEC LR2 128 ; INC LR1 1 ;;
no_carry:
    BLT.S LR3 {{ cr.out0_d2 }} no_wrap ;;
    SET LR3 CR0 ; INC LR4 1 ; ADD LR6 LR6 {{ cr.out0_d0 }} ;;
    BLT.S LR6 LR9 start_carry_done ;;
    DEC LR6 128 ; INC LR5 1 ;;
start_carry_done:
    BLT.S LR4 {{ cr.out0_d1 }} start_ready ;;
    SET LR4 CR0 ; INC LR10 1 ; SET LR5 CR0 ;;
    SET LR6 LR10 ;;
start_ready:
    SET LR1 LR5 ; SET LR2 LR6 ;;
no_wrap:
    INC LR7 1 ;;
    BLT.S LR7 LR9 element ;;
    SET LR7 CR0 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.rows }} element ;;
    HALT ;;
