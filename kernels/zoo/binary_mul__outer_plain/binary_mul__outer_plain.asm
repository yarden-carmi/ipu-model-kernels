{% if blocks == 1 and in0_d0 == 1 and in0_d2 * in0_d3 > 1 %}
 LD.MULT R0 LR0 {{ cr.in1 }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR1 1 ;;
stream:
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.stream_limit }} stream ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
 HALT ;;
{% else %}
{% macro product(mask) %}
 LD.MULT R0 LR2 {{ cr.in1 }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}
 SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
batch:
 SET LR4 CR0 ;;
pixel:
 SET LR2 LR5 ; SET LR3 CR0 ;;
{% if blocks > 1 %}
chunk:
 {{ product('CR15') }}
 INC LR3 1 ; BLT.S LR3 {{ cr.block_limit }} chunk ;;
{% endif %}
 {{ product(cr.tail) }}
 INC LR4 1 ; BLT.S LR4 {{ cr.pixel_limit }} pixel ;;
 ADD LR5 LR5 {{ cr.blocks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batch_limit }} batch ;;
 HALT ;;
{% endif %}
