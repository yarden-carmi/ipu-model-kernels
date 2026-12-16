 SET LR4 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ;;
 SET LR15 CR0 ; SET LR3 CR0 ;;
d0:
 ADD LR6 LR5 CR0 ; SET LR7 CR0 ;;
d3:
 ADD LR8 LR6 CR0 ; SET LR9 CR0 ;;
d2:
 ADD LR0 LR8 CR0 ; SET LR13 CR12 ;;
 BEQ LR13 CR0 tailb ;;
chunk:
 LD.MULT.CYCLIC LR0 {{cr.in0}} LR15 ;;
 MULT.RC.VE LR3 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ; INC LR0 1 ; DEC LR13 1 ;;
 BNE LR13 CR0 chunk ;;
tailb:
 LD.MULT.CYCLIC LR0 {{cr.in0}} LR15 ;;
 MULT.RC.VE LR3 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ; INC LR0 1 ; INC LR11 1 ;;
 ADD LR8 LR8 {{cr.d2_step}} ; INC LR9 1 ;;
 BLT.S LR9 {{cr.in0_d2}} d2 ;;
 ADD LR6 LR6 {{cr.d3_step}} ; INC LR7 1 ;;
 BLT.S LR7 {{cr.in0_d3}} d3 ;;
 ADD LR5 LR5 {{cr.d0_step}} ; INC LR4 1 ;;
 BLT.S LR4 {{cr.in0_d0}} d0 ;;
 HALT ;;
