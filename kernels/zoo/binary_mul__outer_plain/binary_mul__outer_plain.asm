{% macro row(ds) %}
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 MULT.VE LR0 {{ cr.scale_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
 MULT.VE LR0 {{ cr.scale_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SUB LR2 LR2 CR1 ;;
 BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
group:
 SET LR4 CR1 ; BEQ {{ cr.blocks }} CR1 tail ;;
chunk:
 {{ row(cr.ds_pair ~ '.H') }}
 INC LR4 1 ;;
 BLT.S LR4 {{ cr.blocks }} chunk ;;
tail:
 {{ row(cr.ds_pair ~ '.L') }}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.groups }} group ;;
 HALT ;;
dense:
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 MULT.VE LR0 {{ cr.scale_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
 MULT.VE LR0 {{ cr.scale_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR1 {{ cr.total_rows }} dense ;;
 HALT ;;
