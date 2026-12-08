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
 LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
 BNE {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H group ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 BEQ LR2 {{ cr.penultimate }} dense_last ;;
dense_loop:
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; BLT.S LR2 {{ cr.penultimate }} dense_loop ;;
dense_last:
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 HALT ;;
group:
 SET LR3 CR0 ;;
chunk:
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 INC LR3 1 ;;
 BEQ LR3 {{ cr.blocks }} tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; B chunk ;;
tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 BLT.S LR1 {{ cr.total_rows }} group ;;
 HALT ;;
