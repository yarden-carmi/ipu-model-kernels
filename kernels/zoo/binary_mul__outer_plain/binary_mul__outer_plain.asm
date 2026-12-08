{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
 {% if in0_d3 != 32 %}
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
 INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {% if in0_d3 != 224 %}
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(3) %}{{ product('CR1', 'SUB') }}{% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {% endif %}
 {% endif %}
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
 DEC LR5 1 ;;
group:
 {% if (in0_d2 + 127) // 128 <= 32 %}
 {% for chunk in range((in0_d2 + 127) // 128) %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.tail_ds }}.L{% else %}{{ full }}{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 {% endfor %}
 {% else %}
 SET LR3 CR0 ;;
 {% if in0_d2 > 128 %}
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR3 1 ;;
 BEQ LR3 {{ cr.chunks }} lastchunk ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; B chunk ;;
lastchunk:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 {% else %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 {% endif %}
 {% endif %}
 INC LR2 1 ; BLT.S LR2 {{ cr.rowgroups }} group ;;
 HALT ;;
