 SET LR0 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
channel:
 SET LR4 CR0 ; SET LR5 LR8 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
 DEC LR4 1 ; SET LR9 LR3 ;;
pixel:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.valid }}.L ; ADD LR5 LR5 {{ cr.step }} ; ADD LR9 LR9 {{ cr.out0_d1 }} ; INC LR4 1 ; BLT.S LR9 {{ cr.threshold }} nowrap ;;
 SUB LR9 LR9 {{ cr.in0_d2 }} ; SUB LR5 LR5 {{ cr.wrap }} ;;
nowrap:
 LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR6 1 ; BLT.S LR6 {{ cr.nm2 }} pixel ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.valid }}.L ; SET LR7 LR3 ; INC LR4 1 ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BLT.S LR3 {{ cr.channel_last }} advance ;;
 HALT ;;
advance:
 ADD LR8 LR8 {{ cr.out0_d1 }} ; BEQ LR0 CR0 channel ;;
