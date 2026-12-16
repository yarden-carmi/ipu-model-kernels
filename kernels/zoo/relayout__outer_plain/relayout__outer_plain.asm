 SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
 DEC LR0 1 ; DEC LR1 1 ; SET LR15 CR0 ;;
 LD.MULT R0 LR0 {{cr.in0}} ; INC LR0 1 ;;
group:
 SET LR4 {{cr.nchm1}} ;;
 BEQ LR4 CR0 tailb ;;
 SET LR4 {{cr.nchm2}} ;;
full:
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; LD.MULT R0 LR0 {{cr.in0}} ; INC LR0 1 ; INC LR1 1 ; DEC LR4 1 ; BNE LR4 CR0 full ;;
tailb:
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; LD.MULT R0 LR0 {{cr.in0}} ; INC LR0 1 ; INC LR1 1 ; INC LR9 1 ; BLT.S LR9 {{cr.groups_m1}} group ;;
 HALT ;;
