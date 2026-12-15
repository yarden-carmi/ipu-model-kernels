    SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    BEQ LR14 CR0 final ;;
loop:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR2 LR13 loop ;;
final:
    MULT.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    BEQ LR11 CR0 done ;;
zloop:
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR2 LR12 zloop ;;
done:
    HALT ;;
