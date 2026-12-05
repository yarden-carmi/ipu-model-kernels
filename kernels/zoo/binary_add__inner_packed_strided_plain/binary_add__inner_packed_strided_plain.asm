    INC LR12 128 ;;
gather:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR9 1 ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.one }}.L ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.last_lane }} not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
not_full:
    BEQ LR9 {{ cr.in0_d2 }} next_b ;;
    ADD LR3 LR3 {{ cr.stride_rows }} ; ADD LR4 LR4 {{ cr.stride_lanes }} ;;
    BLT.S LR4 LR12 gather ;;
    DEC LR4 128 ; INC LR3 1 ; B gather ;;
next_b:
    SET LR9 CR0 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.in0_d1 }} next_a ;;
    ADD LR6 LR6 {{ cr.in0_d0 }} ;;
    BLT.S LR6 LR12 start_b ;;
    DEC LR6 128 ; INC LR5 1 ;;
start_b:
    SET LR3 LR5 ; SET LR4 LR6 ; B gather ;;
next_a:
    SET LR7 CR0 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.in0_d0 }} finish_gather ;;
    SET LR5 CR0 ; SET LR6 LR8 ; SET LR3 CR0 ;;
    SET LR4 LR8 ; B gather ;;
finish_gather:
    HALT ;;
