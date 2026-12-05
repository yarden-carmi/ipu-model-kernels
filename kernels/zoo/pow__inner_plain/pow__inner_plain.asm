# y = x * x over rows of 128 lanes. One row per trip; the row index is the offset for both tensors.
    SET LR0 CR0 ;;                      # rc_idx = 0, mask_shift = 0
    SET LR2 CR0 ;;                      # R_CYCLIC slot index = 0
    SET LR1 CR0 ;;                      # row i = 0
row_loop:
    LD.MULT.CYCLIC LR1 CR2 LR2 ;;       # R_CYCLIC[0..127] = in0 row i
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    NOP ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L CR3 LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.last }} row_loop ;;
    HALT ;;
