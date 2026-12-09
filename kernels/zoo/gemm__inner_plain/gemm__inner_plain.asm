{# Accumulate each K-lane dot directly into the corresponding output lane. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
 DEC LR7 1 ; SET LR8 {{ cr.batch_count }} ; SET LR15 CR0 ;;
 INC LR15 128 ;;
batch:
 SET LR9 {{ cr.out_rows }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
 SET LR13 LR1 ; SET LR5 CR0 ;;
outrow:
 LD.MULT R0 LR10 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; SET LR4 CR0 ;;
 {% if n % 128 %} INC LR5 1 ;{% else %} SET LR5 CR0 ;{% endif %} ;;
 {% if n % 128 %} BEQ LR5 {{ cr.blocks }} lastrow ;; {% endif %}
 SET LR14 CR0 ;;
 INC LR14 128 ; B lane_start ;;
lastrow:
 SET LR14 {{ cr.last_count }} ;;
lane_start:
 SET LR2 LR13 ; SET LR3 LR11 ; SET LR6 {{ cr.width }} ;;
{% if (k + 127) // 128 <= 32 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for chunk_id in range((k + 127) // 128) %}
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR2 1 ;;
 MULT.RC.VV {{ 'LR0' if chunk_id % 2 == 0 else 'LR15' }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR3 1{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} {{ 'LR15' if chunk_id % 2 == 0 else 'LR0' }}{% endif %} ;;
{% endfor %}
{% else %}
 chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR3 {{ cr.w }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR2 1 ; INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
{% endif %}
 ADD LR11 LR11 {{ cr.width }} ; INC LR4 1 ;;
next_lane:
 BNE LR4 LR14 lane_start ;;
 {% if n % 128 %} BEQ LR5 {{ cr.blocks }} store_tail ;; {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ;;
 {% if n % 128 %} B stored ;;
 store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ;;
 stored: {% endif %}
 {% if n % 128 %} BNE LR5 {{ cr.blocks }} more_rows ;; {% else %} BNE LR10 {{ cr.blocks }} more_rows ;; {% endif %}
 SET LR5 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 ADD LR13 LR13 {{ cr.width }} ;;
 more_rows: BNE LR9 CR0 outrow ;;
 ADD LR1 LR1 {{ cr.batch_stride }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
 HALT ;;
