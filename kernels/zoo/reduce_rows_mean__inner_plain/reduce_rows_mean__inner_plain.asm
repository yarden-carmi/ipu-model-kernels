{# Reduce spatial rows in place, gathering one result into each output lane. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR7 127 ;;
channel:
 SET LR4 CR0 ;;
 {% set unroll = in0_d2 <= 32 and (in0_d3 + 127) // 128 <= 32 and in0_d2 * ((in0_d3 + 127) // 128) <= 200 %}
 {% if unroll %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% endif %}
 {% for y in range(in0_d2) if unroll %}
 {% for x in range((in0_d3 + 127) // 128) if unroll %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if y == 0 and x == 0 %}.FIRST{% endif %} LR3 {{ cr.tail if x == (in0_d3 - 1) // 128 else cr.valid }}.L ; INC LR2 1 {% if y != in0_d2 - 1 or x != (in0_d3 - 1) // 128 %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% if not unroll %}
row:
 SET LR1 CR0 ;;
chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
 BLT.S LR1 {{ cr.chunks }} full_chunk ;;
 {% if false %}{% endif %}
 {% if in0_d2 > 0 %}
 BLT.S CR0 LR4 tail_add ;;
 BLT.S CR1 LR1 tail_add ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.tail }}.L ; INC LR2 1 ;;
 BEQ LR0 CR0 row_end ;;
tail_add:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.tail }}.L ; INC LR2 1 ;;
 BEQ LR0 CR0 row_end ;;
full_chunk:
 BLT.S CR0 LR4 full_add ;;
 BLT.S CR1 LR1 full_add ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.valid }}.L ; INC LR2 1 ;;
 BEQ LR0 CR0 chunk ;;
full_add:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.valid }}.L ; INC LR2 1 ;;
 BEQ LR0 CR0 chunk ;;
row_end:
 INC LR4 1 ; BLT.S LR4 {{ cr.height }} row ;;
 {% endif %}
 {% endif %}
 INC LR6 1 ; INC LR3 1 ; BLT.S LR3 LR7 not_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR3 CR0 ;;
 INC LR5 1 ; BLT.S LR6 {{ cr.rows }} channel ;;
 BEQ LR0 CR0 padding_check ;;
not_full:
 BLT.S LR6 {{ cr.rows }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 INC LR5 1 ;;
padding_check:
 BLT.S LR5 {{ cr.out_padded_rows }} padding ;;
 HALT ;;
padding:
 ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 INC LR5 1 ; BLT.S LR5 {{ cr.out_padded_rows }} padding ;;
 HALT ;;
