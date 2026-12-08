 SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
 SET LR11 CR0 ; SET LR13 CR0 ;;
 INC LR11 128 ; DEC LR10 1 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
row:
 SET LR2 CR0 ; SET LR6 CR0 ; SET LR12 CR0 ;;
 INC LR2 1 ;;
tile:
 LD.MULT R1 LR2 {{ cr.w }} ; SET LR7 CR0 ;;
 INC LR2 1 ;;
  MULT.RC.VV LR11 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
  LD.MULT R1 LR2 {{ cr.w }} ;;
  INC LR2 1 ;;
  MULT.RC.VV LR11 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
channel:
 SET LR3 LR1 ; SET LR9 CR0 ;;
 chunk:
  LD.MULT R0 LR2 {{ cr.w }} ;;
  LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR2 {{ cr.w }} ; INC LR3 1 ; INC LR9 1 ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR2 1 ; BLT.S LR9 {{ cr.chunks }} chunk ;;
 INC LR7 1 ; INC LR12 1 ;;
 BLT.S LR7 {{ cr.fullcount }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR6 1 ;;
 BLT.S LR6 {{ cr.tiles }} tile ;;
 ADD LR1 LR1 {{ cr.chunks }} ; INC LR13 1 ;;
 BLT.S LR13 {{ cr.m }} row ;;
 HALT ;;
