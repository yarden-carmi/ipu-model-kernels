{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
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
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(3) %}
 {{ product('CR1', 'SUB') }}
 {% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
group:
 SET LR4 CR1 ; BEQ {{ cr.blocks }} CR1 tail ;;
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_chunk }} chunk ;;
tail:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.L {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.group_limit }} group ;;
 HALT ;;
dense:
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
 BEQ {{ cr.stream_limit }} CR0 dense_two ;;
 BLT.S {{ cr.stream_limit }} CR0 dense_single ;;
dense_two:
 DEC LR1 1 ;;
dense_loop:
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.stream_limit }} dense_loop ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
 HALT ;;
dense_single:
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 HALT ;;
