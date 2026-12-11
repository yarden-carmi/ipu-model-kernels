{# Gather a spatial column from the nine-pixel packed source groups. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
plane:
    SET LR9 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
width:
    SET LR12 LR1 ; SET LR11 LR14 ; SET LR8 CR0 ;;
    ADD LR3 LR12 LR13 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 9 ;;
pixel:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDB LRD4 LR11 ; INC LR8 1 ; DEC LR10 1 ;;
    ADDBI LRD6 1 ;;
    BEQ LR8 {{ cr.height }} final_store ;;
    BEQ LR6 {{ cr.replicated128 }} full_store ;;
advance:
    BNE LR10 CR0 same_group ;;
    ADD LR12 LR12 {{ cr.group_rows_9 }} ; SET LR11 LR14 ; SET LR10 CR0 ;;
    ADD LR3 LR12 LR13 ; INC LR10 9 ;;
    B pixel ;;
same_group:
    ADD LR3 LR3 {{ cr.width_row_step }} ; INC LR11 {{ in0_d3 % 128 }} ;;
    BLT.S LR11 {{ cr.lane_count }} pixel ;;
    SUB LR11 LR11 {{ cr.lane_count }} ; INC LR3 1 ;;
    B pixel ;;
full_store:
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    B advance ;;
final_store:
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR9 1 ; INC LR14 1 ;;
    BGE.S LR9 {{ cr.width_limit }} next_plane ;;
    BLT.S LR14 {{ cr.lane_count }} width ;;
    SET LR14 CR0 ; INC LR13 1 ;;
    B width ;;
next_plane:
    ADD LR1 LR1 {{ cr.packed_plane }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.plane_total }} plane ;;
    HALT ;;
