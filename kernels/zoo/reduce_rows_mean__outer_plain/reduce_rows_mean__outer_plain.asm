{# Accumulate spatial samples independently for each channel lane. #}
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
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 INC LR2 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ;;
 BEQ LR2 {{ cr.cbm1 }} last ;;
full:
 {{ mean(cr.valid, 'full_block') }}
 BLT.S LR2 {{ cr.cbm1 }} full ;;
last:
 {{ mean(cr.lastv, 'last_block') }}
 BLT.S {{ cr.outrows }} LR2 done ;;
padding:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 INC LR2 1 ; BLT.S LR2 {{ cr.outrows }} padding ;;
done:
 HALT ;;
