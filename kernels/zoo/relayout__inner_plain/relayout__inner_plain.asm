 SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
 DEC LR1 1 ; SET LR9 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
 {# A store consumes the current accumulator, so it must follow its multiply. #}
row:
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 1 ; LD.MULT R0 LR0 {{cr.in0}} ;;
 ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR9 1 ; BLT.S LR9 {{cr.last_row}} row ;;
 HALT ;;
