    SET LR12 CR0 ; SET LR13 CR0 ; SET LR2 CR0 ;;
    SET LR0 CR0 ; DEC LR2 1 ; SET LR9 {{ cr.full_count }} ;;
    DEC LR9 1 ;;
plane:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR14 LR12 ;;
pixel:
    SET LR11 LR14 ; SET LR8 {{ cr.height }} ;;
group:
    SET LR1 LR11 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
gather:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.width_step }} ; BLT.S LR4 LR8 check_full ;;
    BEQ CR0 CR0 store_tail ;;
check_full:
    BLT.S LR4 LR9 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SUB LR8 LR8 {{ cr.full_count }} ; SET LR11 LR1 ; BEQ CR0 CR0 group ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR5 1 ; INC.MODP2 LR6 CR1 7 ;;
    BEQ LR6 CR0 next_chunk ;;
next_pixel:
    BLT.S LR5 {{ cr.width }} pixel ;;
    ADD LR12 LR12 {{ cr.plane_step }} ; INC LR13 1 ;;
    BLT.S LR13 LR15 plane ;;
    HALT ;;
next_chunk:
    INC LR14 1 ; BEQ CR0 CR0 next_pixel ;;
