    SET LR0 CR0 ; LD.LUT 0 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{cr.lut_rsqrt}} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE rsqrt CR15.L {{cr.qf_out0}}.L {{cr.seed}} LR0 ;;
    LD.MULT R1 LR0 {{cr.seed}} ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 128 ;;
    LD.MULT R0 LR1 {{cr.in0}} ; DEC LR3 1 ;;
row_loop:
    MULT.EE LR2 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR4 {{cr.rows}} row_loop ;;
    HALT ;;
