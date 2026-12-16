{# Each row is one (channel, height) of 128 lanes holding in0_d3 valid spatial values.
   A row's scaled sum goes to the channel's lane (channel mod 128), accumulated over the height rows. #}
{% if in0_d2 <= 32 %}
{# Short channels: every height row unrolled; the last row's word carries the channel-count branch. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
chan:
{% for h in range(in0_d2) %}
{% if h == in0_d2 - 1 %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if h == 0 %}.FIRST{% endif %} LR7 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR6 1 ; BEQ LR6 {{ cr.rowsm1 }} final ;;
{% else %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if h == 0 %}.FIRST{% endif %} LR7 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
{% endfor %}
 INC LR7 1 ; BLT.S LR7 {{ cr.lanes }} chan ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; SET LR7 CR0 ;;
 INC LR8 1 ; B chan ;;
final:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;
 HALT ;;
{% else %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
chan:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR9 CR0 ;;
 BEQ LR9 {{ cr.d2m1 }} chan_done ;;
hrow:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR9 1 ; BLT.S LR9 {{ cr.d2m2 }} hrow ;;
chan_done:
 INC LR6 1 ; INC LR7 1 ;;
 BEQ LR6 {{ cr.rows }} final ;;
 BLT.S LR7 {{ cr.ntile }} chan ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; SET LR7 CR0 ;;
 INC LR8 1 ; B chan ;;
final:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;
 HALT ;;
{% endif %}
