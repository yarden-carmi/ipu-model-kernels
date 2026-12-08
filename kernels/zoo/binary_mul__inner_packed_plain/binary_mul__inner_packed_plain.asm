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
 {% for i in range(3) %}
 {{ product('CR1', 'SUB') }}
 {% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {% endif %}
 {% endif %}
 {% if in0_d3 != 32 %}SET LR1 CR0 ; SET LR5 CR0 ;;{% endif %}
 {% if in0_d3 == 50 and in0_d2 == 50 %}
 SET LR2 CR0 ; DEC LR5 1 ;;
 group50:
 {% for i in range(12) %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 {% endfor %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 2 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail50 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero50 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.planes50 }} group50 ;;
 {% else %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 DEC LR1 1 ;;
 {% if in0_d0 * in0_d1 * ((in0_d2 + 3) // 4) * ((4 * in0_d3 + 127) // 128) > 1 %}
loop:
 {% if in0_d3 == 32 %}MULT.RC.VE LR0 CR1{% else %}MULT.RC.VE LR0 LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d3 <= 64 %}{{ cr.store_ds }}.L{% else %}{{ full }}{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.penultimate_rows }} loop ;;
 {% endif %}
 {% if in0_d3 == 32 %}MULT.RC.VE LR0 CR1{% else %}MULT.RC.VE LR0 LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 {% endif %}
 HALT ;;
