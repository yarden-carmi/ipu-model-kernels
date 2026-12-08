 SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
 SET LR12 {{ cr.batch_count }} ;;
batch:
 SET LR9 LR8 ; SET LR13 {{ cr.rows }} ; SET LR3 CR0 ;;
row:
 SET LR6 {{ cr.minusone }} ; SET LR10 {{ cr.blocks }} ;;
block:
 SET LR2 LR9 ; SET LR4 LR6 ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR7 {{ cr.k }} ;;
{% if k > 1 %}
 DEC LR7 1 ;;
dot:
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.width }} ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR7 1 ; BNE LR7 CR1 dot ;;
{% endif %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 DEC LR4 1 ; DEC LR10 1 ; BEQ LR10 CR1 store_tail ;;
 SET LR6 LR4 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B block ;;
store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR3 1 ; DEC LR13 1 ; BEQ LR13 CR1 next_batch ;;
 SET LR11 CR0 ;;
 INC LR11 128 ;;
 BNE LR3 LR11 row ;;
 SET LR3 CR0 ; INC LR9 1 ; B row ;;
next_batch:
 ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
 HALT ;;
