    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R1 LR0 {{cr.bias}} ;;
    INC LR2 128 ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR2 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR1 LR3 row ;;
    HALT ;;
