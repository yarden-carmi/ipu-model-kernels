{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro rows(label) %}
 SET LR5 LR1 ;;
 INC LR5 1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{{ label }}:
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; INC LR5 1 ; DEC LR4 1 ;;
 BNE LR4 CR0 {{ label }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
 INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
  ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
  LD.MULT R0 LR0 {{ cr.scalar }} ;;
  SET LR6 {{ cr.width_compare }}.L ; SET LR7 {{ cr.width_compare }}.H ;;
  BEQ LR6 LR7 scalar_ready ;;
  {{ product('CR0', 'ADD.FIRST') }}
  {% for i in range(3) %}
  {{ product('CR1', 'SUB') }}
  {% endfor %}
  ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
  LD.MULT R0 LR0 {{ cr.scalar }} ;;
 scalar_ready:
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
plane:
 SET LR2 CR0 ;;
group:
 INC LR2 1 ; SET LR4 {{ cr.stream_limit }} ;;
 BEQ LR2 {{ cr.groups }} last_group ;;
 DEC LR4 1 ;;
 BEQ LR4 CR0 group_tail ;;
 {{ rows('group_loop') }}
group_tail:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
  MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 BNE LR2 {{ cr.groups }} group ;;
last_group:
 SET LR4 {{ cr.last_chunk }} ;;
 DEC LR4 1 ;;
 BEQ LR4 CR0 last_tail ;;
 {{ rows('last_loop') }}
last_tail:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
  MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 SET LR4 {{ cr.stream_limit }} ;;
 SUB LR4 LR4 {{ cr.last_chunk }} ;;
 BEQ LR4 CR0 next_plane ;;
zero_loop:
 {{ product('CR0', 'ADD.FIRST') }}
 {{ product('CR0', 'SUB') }}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; DEC LR4 1 ;;
 BNE LR4 CR0 zero_loop ;;
next_plane:
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.planes }} plane ;;
 HALT ;;
