{# Each spatial row is reduced directly into lane zero of its channel output. #}
{% set pack = 1 %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set per = (pack * in0_d3 + 127) // 128 %}
{% set unroll = groups <= 32 and per <= 32 and groups * per <= 200 %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR6 CR0 ; SET LR7 CR0 ;;
channel:
{% if unroll and per == 1 %}
{% if groups == 14 %}
 SET LR1 LR2 ;;
 INC LR1 1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% else %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
{% for y in range(groups) %}
{% if y + 1 < groups %}
{% if groups == 14 %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if y == 0 %}.FIRST{% endif %} LR3 {{ cr.tail }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; {{ 'INC' if ((11 * y + 1) % groups) < 3 else 'DEC' }} LR1 {{ 11 if ((11 * y + 1) % groups) < 3 else 3 }} ;;
{% else %}
 SET LR1 LR2 ;;
 INC LR1 {{ 2 * (y + 1) if 2 * (y + 1) < groups else 2 * (y + 1) - groups + (groups % 2 == 0) }} ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if y == 0 %}.FIRST{% endif %} LR3 {{ cr.tail }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
{% else %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.tail }}.L ; INC LR7 1 ; ADD LR2 LR2 {{ cr.height }} ;;
{% endif %}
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
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.valid }}.L ;;
 B chunk ;;
first_full:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.valid }}.L ; SET LR5 CR1 ;;
 B chunk ;;
tail:
 BEQ LR5 CR0 first_tail ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.tail }}.L ;;
 B row_end ;;
first_tail:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.tail }}.L ; SET LR5 CR1 ;;
row_end:
 INC LR4 1 ;;
 BLT.S LR4 {{ cr.height }} row ;;
{% endif %}
 {% if not (unroll and per == 1) %}INC LR7 1 ;;{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 INC LR6 1 ; BLT.S LR7 {{ cr.rows }} channel ;;
 HALT ;;
