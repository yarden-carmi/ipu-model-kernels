// Gather each output row directly from the two lane-major inputs.
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR6 CR0 ;;
    INC LR13 128 ; INC LR12 64 ; INC LR10 128 ;;
outer:
    SET LR2 CR0 ; ADD LR4 LR3 LR6 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather:
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR4 {{ cr.in1 }} ;;
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; INC LR4 {{ (in0_d2 + 127) // 128 }} ;;
    INC LR2 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR2 LR12 gather ;;
    SET LR5 LR1 ; INC LR1 1 ; ADD LR6 LR6 {{ cr.group_step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    BLT.S LR6 {{ cr.group_limit }} outer ;;
    SET LR6 CR0 ; INC LR11 1 ; INC LR10 1 ;;
    BLT.S LR11 LR13 same_chunk ;;
    SET LR11 CR0 ; SET LR10 LR13 ; INC LR3 1 ;;
same_chunk:
    BLT.S LR1 {{ cr.output_rows }} outer ;;
    HALT ;;
