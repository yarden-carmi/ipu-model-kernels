{# Each spatial row is reduced directly into lane zero of its channel output. #}
{% set pack = [[1, 128 // in0_d3] | max, 2 + 126 * [1, 7 // in0_d3] | min] | min %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set per = (pack * in0_d3 + 127) // 128 %}
{% set unroll = groups <= 32 and per <= 32 and groups * per <= 200 %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR6 CR0 ; SET LR7 CR0 ;;
channel:
{% if unroll %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for y in range(groups) %}
{% for x in range(per) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if y == 0 and x == 0 %}.FIRST{% endif %} LR0 {{ cr.lastds if y == groups - 1 and x == per - 1 else (cr.tail if x == per - 1 else cr.valid) }}.L ; INC LR2 1 {% if y != groups - 1 or x != per - 1 %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endfor %}
{% else %}
 SET LR4 CR0 ; SET LR5 CR0 ;;
row:
 SET LR1 CR0 ;;
chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
 INC LR2 1 ;;
 BEQ LR1 {{ cr.chunks }} tail ;;
 BEQ LR5 CR0 first_full ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.valid }}.L ;;
 B chunk ;;
first_full:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.valid }}.L ; SET LR5 CR1 ;;
 B chunk ;;
tail:
 BEQ LR5 CR0 first_tail ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ;;
 B row_end ;;
first_tail:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ; SET LR5 CR1 ;;
row_end:
 INC LR4 1 ;;
 BLT.S LR4 {{ cr.height }} row ;;
{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
 ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
 ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.rowsm1 }} next ;;
 HALT ;;
next:
 INC LR6 1 ; B channel ;;
 HALT ;;
