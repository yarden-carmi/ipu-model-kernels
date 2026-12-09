{% set f = cr.full ~ '.L' %}
 SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 DEC LR7 1 ; SET LR12 {{ cr.rows }} ;;
row:
 SET LR9 {{ cr.blocks }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
block:
 LD.MULT R0 LR10 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ; SET LR5 CR0 ;;
 SET LR3 {{ cr.k }} ;;
dot:
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; DEC LR3 1 ;;
 INC LR5 1 ;;
 BLT.S LR5 {{ cr.lanes }} nowrap ;;
 SET LR5 CR0 ; INC LR2 1 ;;
nowrap:
 BNE LR3 CR0 dot ;;
 {% if n % 128 %} BEQ LR9 CR1 tail ;; {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 block ;;
 B next ;;
 {% if n % 128 %}
tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
 {% endif %}
next:
 ADD LR6 LR6 {{ cr.width }} ; DEC LR12 1 ; BNE LR12 CR1 row ;;
 HALT ;;
