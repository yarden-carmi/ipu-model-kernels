// The transposed view reads storage offset column*d1 + row.
// All stored widths are multiples of 128, so storage is contiguous in rows.
    INC LR10 128 ;;
    ADD LR11 LR10 LR10 ;;
row:
    SET LR4 LR6 ; SET LR5 LR7 ; SET LR12 {{ cr.out0_d2 }} ;;
chunk:
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR3 LR10 ; SET LR2 CR0 ;;
element:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; ADD LR4 LR4 {{ cr.row_step }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR5 LR5 {{ cr.rem_step }} ;;
    INC LR2 1 ; INC LR3 1 ; BLT.S LR5 LR10 normalized ;;
    DEC LR5 128 ; INC LR4 1 ;;
normalized:
    BLT.S LR3 LR11 element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR12 128 ;;
    INC LR1 1 ;;
    BNE LR12 CR0 chunk ;;
    INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR7 LR10 row_check ;;
    SET LR7 CR0 ; INC LR6 1 ;;
row_check:
    BLT.S LR8 {{ cr.out0_d1 }} row ;;
    BGE.S LR1 {{ cr.total_rows }} done ;;
padding:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.total_rows }} padding ;;
done:
    HALT ;;
