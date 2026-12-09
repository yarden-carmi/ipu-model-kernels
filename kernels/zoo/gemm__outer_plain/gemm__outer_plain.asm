 {% macro dotblock(count, label) %}
 LD.MULT R0 LR14 {{ cr.w }} ; SET LR5 CR0 ;;
 INC LR14 1 ; DEC LR5 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
 {% if count > 1 %}
 INC LR3 {{ count - 1 }} ;;
{{ label }}:
 MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.width }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR5 1 ; DEC LR3 1 ; BNE LR3 CR1 {{ label }} ;;
 {% endif %}
 MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.width }} ; INC LR5 1 ;;
 {% endmacro %}
 SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 DEC LR7 1 ; SET LR12 {{ cr.batch }} ;;
batch:
 SET LR10 CR0 ; SET LR11 CR0 ; SET LR9 {{ cr.blocks }} ;;
channel:
 SET LR13 CR0 ; SET LR8 {{ cr.rows }} ;;
tile:
 LD.MULT R0 LR10 {{ cr.b }} ; SET LR14 LR11 ; ADD LR2 LR6 LR13 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 {% if k // 128 %}
 SET LR4 CR0 ;;
 INC LR4 {{ k // 128 }} ;;
chunk:
 {{ dotblock(128, 'dot') }}
 DEC LR4 1 ;;
 BNE LR4 CR0 chunk ;;
 {% endif %}
 {% if k % 128 %}
 {{ dotblock(k % 128, 'tail_dot') }}
 {% endif %}
 BEQ LR8 CR1 last_tile ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR13 1 ; DEC LR8 1 ; B tile ;;
last_tile:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR10 1 ; DEC LR9 1 ;;
 SET LR11 LR14 ; BNE LR9 CR0 channel ;;
 ADD LR6 LR6 {{ cr.batch_advance }} ; DEC LR12 1 ;;
 BNE LR12 CR0 batch ;;
 HALT ;;
