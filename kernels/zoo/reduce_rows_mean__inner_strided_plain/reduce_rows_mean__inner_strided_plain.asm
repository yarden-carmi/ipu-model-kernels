{# Each input row is one (d2, d1) pair of 128 lanes holding in0_d3 valid values; its mean lands in R_ACC lane d1
   of the item (d2). An item's d1 means are stored as one output row (lanes d1), then three zero rows. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
 SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 DEC LR8 1 ;;
item:
 SET LR7 CR0 ; SET LR9 CR0 ;;
 DEC LR7 1 ;;
chan:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.valid }}.L ; INC LR2 1 ; INC LR7 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR9 {{ cr.d1m1 }} chan ;;
 INC LR8 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 INC LR8 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dszero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 INC LR8 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dszero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 INC LR8 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dszero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR6 1 ; BLT.S LR6 {{ cr.d2m1 }} item ;;
 HALT ;;
