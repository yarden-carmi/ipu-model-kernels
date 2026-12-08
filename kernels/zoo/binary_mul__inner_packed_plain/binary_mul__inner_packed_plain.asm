{# The input is already packed in the output layout; process it directly,
   without a staging plane or a separate packing pass. #}
{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% if in0_d3 == 32 and in0_d2 % 4 == 0 %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 {% if in0_d0 * in0_d1 * ((in0_d2 + 3) // 4) > 1 %}
fast_loop:
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 LR15 fast_loop ;;
 {% endif %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
 HALT ;;
{% else %}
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
 {% if in0_d3 != 224 %}
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(3) %}{{ product('CR1', 'SUB') }}{% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {% endif %}
 {% endif %}
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
group:
 {% if in0_d2 % 4 != 0 %}
 BEQ LR4 {{ cr.groups_per_plane }} partial_group ;;
 {% endif %}
 SET LR3 CR0 ;;
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR3 1 ;;
 BEQ LR3 {{ cr.chunks }} lastchunk ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; B chunk ;;
lastchunk:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR2 {{ cr.rowgroups }} group ;;
 HALT ;;
 {% if in0_d2 % 4 != 0 %}
partial_group:
 {% set valid = (in0_d2 % 4) * in0_d3 %}
 {% macro partial_row(ds) %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {% if in0_d3 == 32 %}CR1{% else %}LR0{% endif %} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 {% endmacro %}
 {% for i in range((4 * in0_d3 + 127) // 128) %}
 {{ partial_row(full if (i + 1) * 128 <= valid else (cr.partial_ds ~ '.L' if i * 128 < valid else cr.zero50 ~ '.L')) }}
 {% endfor %}
 SET LR4 CR0 ; INC LR2 1 ; BLT.S LR2 {{ cr.rowgroups }} group ;;
 HALT ;;
 {% endif %}
{% endif %}
