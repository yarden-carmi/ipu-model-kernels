{% macro row(ds) %}
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BEQ {{ cr.full }}.L {{ cr.tail }}.L dense ;;
group:
 SET LR3 CR1 ; BEQ LR3 {{ cr.chunks }} last ;;
chunk:
 {{ row(cr.full) }}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.chunks }} chunk ;;
last:
 {{ row(cr.tail) }}
 INC LR2 1 ;;
 BLT.S LR2 {{ cr.groups }} group ;;
 HALT ;;
dense:
 LD.MULT R0 LR0 {{ cr.in0 }} ;;
 BEQ LR1 {{ cr.last_row }} dense_single ;;
 DEC LR1 1 ;;
dense_loop:
 MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} dense_loop ;;
 MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
 HALT ;;
dense_single:
 MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 HALT ;;
