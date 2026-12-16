{# Each input plane (d0 index) holds d1 items of d2 values, 128 lanes a row: rows stored in order. The output packs 16
   items of d1 to a group of 16 * d2 words, so each plane is followed by pad rows, stored as zero. One row copied per
   trip: a loop over the plane's rows inside a loop over the planes. #}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
plane:
    SET LR9 CR0 ;;
row:
    LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR9 1 ;;
    BLT.S LR9 {{cr.plane_rows}} row ;;
    SET LR11 CR0 ;;
    BGE.S LR11 {{cr.plane_pad}} pad_done ;;
pad:
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR11 1 ; BLT.S LR11 {{cr.pad_last}} pad ;;
pad_done:
    INC LR10 1 ;;
    BLT.S LR10 {{cr.planes}} plane ;;
    HALT ;;
