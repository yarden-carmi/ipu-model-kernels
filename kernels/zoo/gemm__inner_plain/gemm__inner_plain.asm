{% macro mac() %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; DEC LR7 1 ; BEQ LR7 CR1 finished ;;
 BLT.S LR3 {{ cr.endlane }} lane ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
 DEC LR5 1 ; SET LR10 {{ cr.rows }} ;;
row:
 SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
 DEC LR4 1 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 {{ cr.k }} ;;
chunk:
 LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
lane:
 {{ mac() }}
 INC LR2 1 ; B chunk ;;
finished:
 DEC LR6 1 ; BEQ LR6 CR1 last ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR8 LR8 {{ cr.inchunks }} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
 HALT ;;
