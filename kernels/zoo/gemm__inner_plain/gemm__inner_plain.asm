 SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
 DEC LR7 1 ; SET LR8 {{ cr.rows }} ; SET LR15 CR0 ;;
 INC LR15 128 ;;
row:
 SET LR9 {{ cr.blocks }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
block:
 LD.MULT R0 LR10 {{ cr.b }} ; SET LR4 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 {% if n % 128 %}
 {% if n >= 128 %}
 BEQ LR9 CR1 tail_block ;;
 {% endif %}
 {% endif %}
 SET LR14 {{ cr.lanes }} ; B compute ;;
 {% if n % 128 %}
tail_block:
 SET LR14 {{ cr.last_count }} ;;
 {% endif %}
compute:
 SET LR2 LR1 ; SET LR6 {{ cr.width }} ;;
 {% if (k + 127) // 128 <= 32 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% for chunk_id in range((k + 127) // 128) %}
 LD.MULT R0 LR11 {{ cr.w }} ; INC LR2 1 ;;
 MULT.RC.VV {{ 'LR0' if chunk_id % 2 == 0 else 'LR15' }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR11 1{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} {{ 'LR15' if chunk_id % 2 == 0 else 'LR0' }}{% endif %} ;;
 {% endfor %}
 {% else %}
chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR11 {{ cr.w }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR2 1 ; INC LR11 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
 {% endif %}
 INC LR4 1 ;;
 BLT.S LR4 LR14 compute ;;
 {% if n % 128 %}
 BEQ LR9 CR1 store_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 block ;;
 B next_row ;;
 {% if n % 128 %}
store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
 {% endif %}
next_row:
 ADD LR1 LR1 {{ cr.width }} ; DEC LR8 1 ; BNE LR8 CR1 row ;;
 HALT ;;
