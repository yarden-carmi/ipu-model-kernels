{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {% if in0_d3 != 32 %}
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
 INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 SET LR6 {{ cr.width_compare }}.L ; SET LR7 {{ cr.width_compare }}.H ;;
 {% if in0_d3 == 32 %}
 BEQ CR0 CR0 scalar_ready ;;
 {% endif %}
 BEQ LR6 LR7 scalar_ready ;;
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(3) %}
 {{ product('CR1', 'SUB') }}
 {% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 scalar_ready:
 {% endif %}
 SET LR1 CR0 ; SET LR3 CR0 ;;
 {% set pack = 1 %}
  {% if in0_d2 * pack <= 128 %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR5 CR0 ;;
 DEC LR1 1 ;;
  {% if in0_d0 * in0_d1 * in0_d3 > 1 %}
 packed_loop:
  {% if in0_d3 == 32 %}MULT.RC.VE LR0 CR1{% else %}MULT.RC.VE LR0 LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.planes_minus_one }} packed_loop ;;
 {% endif %}
 {% if in0_d3 == 32 %}MULT.RC.VE LR0 CR1{% else %}MULT.RC.VE LR0 LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 HALT ;;
  {% else %}
 plane:
 {% if in0_d3 == 32 and in0_d2 % 4 == 0 %}
 {% for i in range(4) %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; INC LR3 1 ;;
 {% endfor %}
 BLT.S LR3 {{ cr.planes }} plane ;;
 HALT ;;
 {% else %}
 {% set pack = 1 %}
   {% if (in0_d2 * pack + 127) // 128 <= 32 %}
  LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR5 LR1 ;;
  DEC LR1 1 ;;
   {% for i in range((in0_d2 * pack + 127) // 128 - 1) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ;;
 {% endfor %}
 {% else %}
 SET LR4 {{ cr.stream_limit }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR5 LR1 ;;
 INC LR5 1 ; DEC LR4 1 ;;
 BEQ LR4 CR0 tail ;;
row:
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; INC LR5 1 ; DEC LR4 1 ;;
 BNE LR4 CR0 row ;;
 tail:
 {% endif %}
 {% endif %}
   MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST {% if (in0_d2 * pack + 127) // 128 <= 32 %}; INC LR1 1{% endif %} ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
  INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.plane_last }} plane ;;
 HALT ;;
 {% endif %}
