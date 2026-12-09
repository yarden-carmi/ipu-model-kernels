{# Each output channel and group of 64 rows is accumulated directly into
   the packed output lanes; dot products reduce over the input K lanes. #}
 SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 SET LR12 {{ cr.channels }} ; SET LR13 CR0 ;;
 DEC LR13 1 ;;
channel:
 SET LR8 CR0 ; SET LR9 {{ cr.groups }} ; SET LR14 {{ cr.rowcount }} ;;
group:
 LD.MULT.CYCLIC LR10 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 CR0 ; SET LR7 LR8 ;;
 DEC LR6 1 ;;
 SET LR5 CR0 ;; INC LR5 {{ [64, 128 // out0_d0] | min }} ;;
 BLT.S LR14 LR5 short_group ;;
 B row ;;
short_group:
 SET LR5 LR14 ;;
row:
 SET LR15 LR7 ; SET LR2 LR7 ; SET LR4 LR10 ;;
 DEC LR2 1 ;;
 {% for b in range(out0_d0) %}
 {% if b > 0 %}
 ADD LR15 LR15 {{ cr.batchstep }} ; SET LR4 LR10 ;;
 SET LR2 LR15 ;; DEC LR2 1 ;;
 {% endif %}
  LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
  {% if (k+127)//128 > 32 %}
  LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR3 CR0 ;;
  INC LR3 {{ (k+127)//128 - 1 }} ;;
chunk_loop_{{ b }}:
  LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
  DEC LR3 1 ; BEQ LR3 CR1 chunk_last_{{ b }} ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; B chunk_loop_{{ b }} ;;
chunk_last_{{ b }}:
  MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
  {% else %}
  {% for c in range((k+127)//128) %}
 LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L {% if c == 0 %}; INC LR6 1{% endif %}{% if c + 1 < (k+127)//128 %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
  {% endfor %}
  {% endif %}
 {% endfor %}
 ADD LR7 LR7 {{ cr.width }} ; DEC LR5 1 ; DEC LR14 1 ; BNE LR5 CR1 row ;;
 DEC LR9 1 ; BEQ LR9 CR1 last_group ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR8 LR7 ; B group ;;
last_group:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; ADD LR10 LR10 {{ cr.channelstep }} ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
 HALT ;;
