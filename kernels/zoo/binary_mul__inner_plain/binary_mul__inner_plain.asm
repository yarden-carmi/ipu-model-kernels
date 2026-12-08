{# Generate the 1/8 scalar in the input format, then stream each physical row. #}
{% set full = cr.ds_pair ~ '.H' %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
 INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 {% for i in range(3) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
 {% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 SET LR1 CR0 ; SET LR2 CR0 ;;
 {% if in0_d3 <= 128 or in0_d3 % 128 == 0 %}
 DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 INC LR1 1 ;;
 {% if in0_d0 * in0_d1 * in0_d2 * ((in0_d3 + 127) // 128) > 1 %}
fast_loop:
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; BLT.S LR1 LR15 fast_loop ;;
 {% endif %}
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
 HALT ;;
 {% else %}
loop:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 INC LR2 1 ; BEQ LR2 {{ cr.chunks }} tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; B loop ;;
tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 SET LR2 CR0 ; INC LR1 1 ; BLT.S LR1 LR15 loop ;;
 HALT ;;
 {% endif %}
