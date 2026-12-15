{# The view interleaves channels by rows; each reduction occupies one input row. #}
 SET LR0 CR0 ; SET LR3 CR0 ;;
channel:
 SET LR4 CR0 ; SET LR5 LR3 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
 DEC LR4 1 ;;
pixel:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.valid }}.L ; ADD LR5 LR5 {{ cr.out0_d1 }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR4 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.nm2 }} pixel ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.valid }}.L ; SET LR7 LR3 ; INC LR4 1 ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BLT.S LR3 {{ cr.channel_last }} channel ;;
 HALT ;;
