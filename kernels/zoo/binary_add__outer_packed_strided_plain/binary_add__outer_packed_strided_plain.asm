// Scan the input's stored row-major elements in view order.  The view's
// lane-packed output order is precisely that scan for d1 divisible by 8.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
row:
    SET LR2 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
gather:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR5 1 ; ADD LR3 LR3 {{ cr.row_step }} ;;
    BLT.S LR5 {{ cr.dimensions }}.L advanced ;;
    SET LR5 CR0 ; INC LR6 1 ; ADD LR8 LR8 {{ cr.base_step }} ;;
    BLT.S LR8 {{ cr.base_limit }}.L base_ready ;;
    SET LR8 LR7 ; INC LR9 1 ;;
base_ready:
    BLT.S LR6 {{ cr.dimensions }}.H set_source ;;
    SET LR6 CR0 ; INC LR7 1 ; SET LR9 CR0 ;;
    SET LR8 LR7 ;;
set_source:
    SET LR3 LR9 ; SET LR4 LR8 ;;
advanced:
    BLT.S LR2 {{ cr.gather_limit }} more_gather ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BLT.S LR1 LR11 next ;;
    HALT ;;
next:
    INC LR1 1 ; B row ;;
more_gather:
    INC LR2 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B gather ;;
