 SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
 DEC LR13 1 ; SET LR15 {{ cr.batches }} ;;
batch:
 SET LR6 LR14 ; SET LR9 CR0 ; SET LR8 CR0 ;;
pixel:
 SET LR7 CR0 ; SET LR10 CR0 ;;
chunk:
 LD.MULT R0 LR7 {{ cr.w }} ; SET LR5 LR6 ; SET LR3 LR9 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ; SET LR4 CR0 ;;
{% if k > 1 %}
kloop:
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; ADD LR5 LR5 {{ cr.step }} ;;
 ADD LR3 LR3 {{ cr.rem }} ;;
 BLT.S LR3 LR1 nocarry ;;
 DEC LR3 128 ; INC LR5 1 ;;
nocarry:
 LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; BLT.S LR4 {{ cr.km1 }} kloop ;;
{% endif %}
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
 BLT.S LR10 LR11 storefull ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; B stored ;;
storefull:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
stored:
 INC LR10 1 ;;
 BLT.S LR10 LR2 chunk ;;
 INC LR9 1 ; INC LR8 1 ;;
 BLT.S LR9 LR1 pixelnext ;;
 SET LR9 CR0 ; INC LR6 1 ;;
pixelnext:
 BLT.S LR8 {{ cr.pixels }} pixel ;;
 ADD LR14 LR14 {{ cr.width }} ; DEC LR15 1 ;;
 BNE LR15 CR0 batch ;;
 HALT ;;
