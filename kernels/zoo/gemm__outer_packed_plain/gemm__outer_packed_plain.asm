 SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 SET LR10 CR0 ; SET LR11 {{ cr.batch }} ; SET LR12 {{ cr.width }} ;;
 SET LR6 CR0 ;;
 DEC LR6 1 ;;
batch:
 SET LR12 {{ cr.width }} ; SET LR9 CR0 ; SET LR10 CR0 ;;
row:
 SET LR7 CR0 ; SET LR14 LR2 ;;
tile:
 LD.MULT R0 LR15 {{ cr.w }} ; SET LR4 LR8 ;;
 LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 LR1 ; INC LR7 1 ;;
pair:
 ADD LR5 LR4 LR9 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
{% if k > 1 %}
{% if k % 2 %}
 DEC LR3 1 ; BEQ LR3 CR1 pair_end ;;
{% else %}
 DEC LR3 1 ;;
{% endif %}
{% if in0_d1 <= 64 %}
 SET LR13 LR10 ;;
 INC LR13 {{ in0_d1 }} ;;
{% else %}
 SET LR5 LR9 ; SET LR13 LR10 ;;
{% if in0_d1 // 128 %} INC LR5 {{ in0_d1 // 128 }} ;; {% endif %}
{% if in0_d1 % 128 %}
 INC LR13 {{ in0_d1 % 128 }} ;;
 BLT.S LR10 {{ cr.limit }} no_carry ;;
 INC LR5 1 ; DEC LR13 128 ;;
no_carry:
{% endif %}
 ADD LR5 LR4 LR5 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endif %}
 LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ADD LR4 LR4 {{ cr.pitch }} ; BNE LR3 CR0 pair ;;
{% endif %}
pair_end:
 DEC LR14 1 ; BEQ LR14 CR1 last_tile ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; B tile ;;
last_tile:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR10 1 ; DEC LR12 1 ;;
 BLT.S LR10 {{ cr.lanes }} next_row ;;
 SET LR10 CR0 ; INC LR9 1 ;;
next_row:
 BNE LR12 CR0 row ;;
 ADD LR8 LR8 {{ cr.batchrows }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
 HALT ;;
