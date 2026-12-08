{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {% if in0_d3 != 32 %}
 {{ product('CR0', 'ADD.FIRST') }}
 DEC LR0 1 ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
 {{ product('CR0', 'ADD.FIRST') }}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {{ product('CR0', 'ADD.FIRST') }}
 {{ product('CR1', 'SUB') }}
 {% if in0_d3 == 256 %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {{ product('CR0', 'ADD.FIRST') }}
 {{ product('CR1', 'SUB') }}
 {{ product('CR1', 'SUB') }}
 {{ product('CR1', 'SUB') }}
 {{ product('CR1', 'SUB') }}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;;
 {% else %}
 {{ product('CR1', 'SUB') }}
 {{ product('CR1', 'SUB') }}
 {% endif %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {% endif %}
 {% if in0_d3 > 128 and in0_d3 % 128 != 0 %}
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
wide_group:
 SET LR4 CR0 ;;
wide_chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.wide_full }} wide_chunk ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.wide_groups }} wide_group ;;
 HALT ;;
 {% else %}
 SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 {% if in0_d0 * in0_d1 * in0_d2 * ((in0_d3 + 127) // 128) > 1 %}
loop:
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 LR15 loop ;;
 {% endif %}
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
 HALT ;;
 {% endif %}
