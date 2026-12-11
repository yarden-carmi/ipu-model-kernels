    SET LR0 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    INC LR14 128 ;;
outer:
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 LR9 ;;
    SET LR12 CR0 ; SET LR5 LR9 ;;
middle:
    SET LR1 LR10 ; SET LR4 LR11 ; SET LR3 LR12 ;;
    SET LR7 CR0 ;;
inner:
    SET LR13 LR1 ; BLT.S LR4 LR14 in0_first ;;
    INC LR13 1 ;;
in0_first:
    LD.MULT R0 LR13 {{ cr.in0 }} ; SET LR15 LR5 ;;
    SET LR13 LR4 ; INC LR15 128 ;;
    BLT.S LR13 LR14 in0_lane ;;
    SUB LR13 LR13 LR14 ;;
in0_lane:
    MULT.EE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    MULT.EE LR15 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.one }}.L ;;
    INC LR2 1 ; INC LR7 1 ;;
    INC LR3 {{ ((in1_d1 + 63) // 64) * ((in1_d0 * 64 + 127) // 128) }} ; INC LR1 {{ ((in0_d0 * in0_d1) // in0_d2) * ((in0_d2 + 127) // 128) }} ; INC LR4 {{ (in0_d0 * in0_d1) % in0_d2 }} ; BLT.S LR2 LR14 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR2 CR0 ;;
    INC LR6 1 ;;
not_full:
    BLT.S LR4 {{ cr.out0_d2 }} no_wrap ;;
    SUB LR4 LR4 {{ cr.out0_d2 }} ; INC LR1 {{ (in0_d2 + 127) // 128 }} ;;
no_wrap:
    BLT.S LR7 {{ cr.out0_d2 }} inner ;;
    INC LR11 {{ in0_d0 }} ;;
    BLT.S LR11 {{ cr.out0_d2 }} start_ok ;;
    SUB LR11 LR11 {{ cr.out0_d2 }} ; INC LR10 {{ (in0_d2 + 127) // 128 }} ;;
start_ok:
    INC LR5 {{ in1_d0 }} ; INC LR8 1 ;;
    BLT.S LR5 LR14 in1_ok ;;
    SUB LR5 LR5 LR14 ; INC LR12 1 ;;
in1_ok:
    BLT.S LR8 {{ cr.out0_d1 }} middle ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.out0_d0 }} outer ;;
    HALT ;;
