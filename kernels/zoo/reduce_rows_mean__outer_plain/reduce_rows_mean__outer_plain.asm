{# Scale each spatial sample before accumulating, keeping sums in ACC until the final store. #}
{% macro mean(ds, label) %}
 SET LR5 LR2 ; SET LR4 CR1 ;;
 LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
 BLT.S LR4 {{ cr.n }} {{ label }}_first ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 BEQ LR0 CR0 {{ label }}_store ;;
{{ label }}_first:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.cb }} ;;
 BLT.S LR4 {{ cr.nm1 }} {{ label }}_pipe ;;
 BEQ LR0 CR0 {{ label }}_last ;;
{{ label }}_pipe:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.cb }} ; INC LR4 1 ; BLT.S LR4 {{ cr.nm2 }} {{ label }}_pipe ;;
{{ label }}_last:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{{ label }}_store:
 ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 SET LR9 CR0 ; SET LR10 CR0 ;;
 {{ label }}_scatter:
 MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADDBI LRD6 1 ; INC LR10 1 ;;
 INC LR3 1 ;;
 BEQ LR3 LR11 {{ label }}_done ;;
 BLT.S LR10 LR12 {{ label }}_scatter ;;
 {{ label }}_done:
 INC LR2 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR12 CR0 ;;
 INC LR12 128 ;;
 BEQ LR2 {{ cr.cbm1 }} last ;;
full:
 {{ mean(cr.valid, 'full_block') }}
 BLT.S LR2 {{ cr.cbm1 }} full ;;
last:
 {{ mean(cr.lastv, 'last_block') }}
 HALT ;;
