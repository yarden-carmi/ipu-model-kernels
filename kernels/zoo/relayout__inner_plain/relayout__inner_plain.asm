 SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
row:
 LD.MULT.CYCLIC LR0 {{cr.in0}} LR15 ;;
 SET LR3 CR0 ; SET LR4 {{cr.qm1}} ;;
 BEQ LR4 CR0 tailb ;;
full:
 MULT.RC.VE LR3 CR1 0 LR15 {{cr.full128}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{cr.full32}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ; INC LR3 32 ; DEC LR4 1 ;;
 BNE LR4 CR0 full ;;
tailb:
 MULT.RC.VE LR3 CR1 0 LR15 {{cr.full128}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ; INC LR0 1 ; BLT.S LR0 {{cr.rows_m1}} row ;;
 HALT ;;
