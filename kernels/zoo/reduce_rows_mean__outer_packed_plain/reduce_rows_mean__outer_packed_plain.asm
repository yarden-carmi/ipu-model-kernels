{% if in0_d1 == 288 and in0_d2 == 7 and in0_d3 == 7 %}
{# Each packed pair has its second vector shifted by 32 lanes. #}
 SET LR0 CR0 ; SET LR1 {{ cr.slotlane }} ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
 INC LR6 128 ;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
block:
 {% for y in range(7) %}
 {% for x in range(3) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if y == 0 and x == 0 %}.FIRST{% endif %} ; ADD LR2 LR2 {{ cr.slotrow }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR6 ;;
 MULT.RC.VE LR1 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.slotrow }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% endfor %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if y < 6 %} ; ADD LR2 LR2 {{ cr.stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
 {% endfor %}
 BEQ LR4 {{ cr.slotrow }} last_block ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ;;
 INC LR3 1 ; SET LR2 LR4 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B block ;;
last_block:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; HALT ;;
{% else %}
{# Traverse each channel in the packed spatial-pair layout. #}
{% set pairs = in0_d2 * ((in0_d3 + 1) // 2) %}
{% macro pair(first=false, prefetch=false, repeat=false) %}
 MULT.EE LR4 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if first %}.FIRST{% endif %} LR6 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.stride }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR9 1 ;;
 MULT.EE LR5 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.stride }}{% if prefetch %} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}{% if repeat %} ; BLT.S LR9 {{ cr.loop_end }} pair_loop{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
 SET LR5 {{ cr.slotlane }} ; SET LR10 CR0 ; SET LR11 {{ cr.slotrow }} ;;
 SET LR7 CR0 ; SET LR8 CR0 ;;
channel:
 SET LR2 LR10 ; SET LR3 LR11 ; SET LR9 CR0 ;;
 {% if in0_d3 % 2 == 0 %}
 {# Each product prefetches the next sample, including across pair boundaries. #}
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 {{ pair(first=true, prefetch=pairs > 1) }}
 {% if pairs > 2 %}
pair_loop:
 {{ pair(prefetch=true, repeat=true) }}
 {% endif %}
 {% if pairs > 1 %}
 {{ pair() }}
 {% endif %}
 {% else %}
 LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR12 CR1 ;;
 MULT.EE LR4 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.stride }} ; INC LR9 1 {% if in0_d3 > 1 %}; LD.MULT R0 LR3 {{ cr.in0 }}{% endif %} ;;
 {% if in0_d3 > 1 %}
 MULT.EE LR5 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.stride }} ;;
 {% else %}
 ADD LR3 LR3 {{ cr.stride }} ;;
 {% endif %}
 {% if in0_d2 * ((in0_d3 + 1) // 2) > 1 %}
loop:
 {% if in0_d3 % 2 %}
 BNE LR12 {{ cr.xgroups }} x_not_end ;;
 SET LR12 CR0 ;;
x_not_end:
 INC LR12 1 ;;
 {% endif %}
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 MULT.EE LR4 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.stride }} ; INC LR9 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
 {% if in0_d3 % 2 %}
 BEQ LR12 {{ cr.xgroups }} skip_second ;;
 {% endif %}
 MULT.EE LR5 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.stride }} ;;
 {% if in0_d3 % 2 %}B group_end ;;
skip_second:
 ADD LR3 LR3 {{ cr.stride }} ;;
group_end:{% endif %}
 BLT.S LR9 {{ cr.loop_end }} loop ;;
 {% endif %}
 {% endif %}
 INC LR7 1 ;;
 BEQ LR7 {{ cr.rows }} final ;;
 INC.MODP2 LR4 CR1 7 ; INC.MODP2 LR5 CR1 7 ; INC.MODP2 LR6 CR1 7 ;;
 BNE LR4 CR0 no_wrap0 ;;
 INC LR10 1 ;;
no_wrap0:
 BNE LR5 CR0 no_wrap1 ;;
 INC LR11 1 ;;
no_wrap1:
 BNE LR6 CR0 channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; SET LR6 CR0 ;;
 INC LR8 1 ; B channel ;;
final:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 HALT ;;
{% endif %}
