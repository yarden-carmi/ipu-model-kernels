{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
 SET LR0 CR0 ;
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
 SET LR1 CR0 ; SET LR2 CR0 ;;
 INC LR2 128 ;;
 BNE {{ cr.height_tail }} LR2 general ;;
 SET LR2 CR0 ;;
 DEC LR2 1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 BEQ LR1 {{ cr.row_limit }} fast_last ;;
 INC LR1 1 ;;
fast_loop:
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.row_limit }} fast_loop ;;
fast_last:
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
 HALT ;;
general:
 SET LR2 CR0 ;;
loop:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 INC LR2 1 ;;
 BNE LR2 {{ cr.out_blocks }} full_store ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ; B next ;;
full_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next:
 INC LR1 1 ; BLT.S LR1 {{ cr.row_limit }} loop ;;
 HALT ;;
