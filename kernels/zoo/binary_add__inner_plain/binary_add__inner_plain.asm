    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR2 128 ; SET LR13 CR0 ; SET LR12 CR0 ;;
    INC LR13 128 ;;
plane:
    SET LR6 CR0 ;;
column:
    SET LR7 CR0 ; SET LR8 LR3 ;;
    ADD LR8 LR8 LR6 ;;
    SET LR9 CR0 ;;
    # The input's axis-3 lanes must be gathered into axis-2 output lanes.
chunk:
    SET LR10 CR0 ; SET LR11 LR13 ;;
    DEC LR10 1 ;;
    BNE LR9 {{ cr.chunk_end }} gather_setup ;;
    SET LR11 LR14 ;;
gather_setup:
    DEC LR11 2 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
gather:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR10 1 ; ADD LR8 LR8 {{ cr.width_chunks }} ; BLT.S LR10 LR11 gather ;;
    LD.MULT R1 LR1 {{ cr.operand }} ;;
    BNE LR9 {{ cr.chunk_end }} full_store ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B stored ;;
full_store:
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
    INC LR9 1 ; INC LR1 1 ;;
    BLT.S LR9 {{ cr.chunks }} chunk ;;
    INC LR4 1 ; INC LR5 1 ;;
    BGE.S LR5 {{ cr.width }} next_plane ;;
    BLT.S LR4 LR13 column ;;
    SET LR4 CR0 ; INC LR6 1 ; B column ;;
next_plane:
    ADD LR3 LR3 {{ cr.plane_rows }} ; SET LR5 CR0 ;;
    SET LR4 CR0 ; INC LR12 1 ;;
    BLT.S LR12 LR15 plane ;;
    HALT ;;
