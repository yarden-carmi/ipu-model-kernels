 SET LR0 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
 SET LR14 CR0 ; DEC LR3 1 ;;
batch:
 SET LR2 CR0 ; SET LR4 CR0 ;;
channel:
 SET LR1 CR0 ; SET LR7 LR15 ;;
row:
 MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.weights}} ;;
 SET LR10 CR0 ; SET LR11 {{cr.group}} ;;
 SET LR12 {{cr.pixels}} ;;
 SUB LR12 LR12 LR1 ;;
 BGE.S LR12 LR11 count_ready ;;
 SET LR11 LR12 ;;
count_ready:
 SET LR5 LR4 ;;
pixel:
 LD.MULT R0 LR4 {{cr.weights}} ; SET LR5 LR4 ;;
 MULT.EE LR14 CR1 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; LD.MULT R0 LR7 {{cr.in0}} ; INC LR5 1 ;;
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ;;
 MULT.RC.VV LR14 R0 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.full}}.L ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ; INC LR5 1 ;;
 MULT.RC.VV LR14 R0 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.full}}.L ; INC LR7 1 ; INC LR1 1 ;;
 INC LR10 1 ;;
 BLT.S LR10 LR11 pixel ;;
 BGE.S LR1 {{cr.pixels}} last_row ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.groupds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; B row ;;
last_row:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
 INC LR4 3 ; INC LR2 1 ;;
 BLT.S LR2 {{cr.out0_d1}} channel ;;
 ADD LR15 LR15 {{cr.pixels}} ; INC LR0 1 ;;
 BLT.S LR0 {{cr.out0_d0}} batch ;;
 HALT ;;
