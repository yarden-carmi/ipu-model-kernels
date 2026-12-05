{% macro mean(ds, label, nextlabel) %}
 SET LR2 LR3 ; SET LR5 LR3 ; SET LR4 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BEQ {{ cr.n }} CR1 {{ label }}_single ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.cb }} ; BLT.S LR0 {{ cr.nm2 }} {{ label }}_pipe ;;
 BEQ LR0 CR0 {{ label }}_last ;;
{{ label }}_pipe:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.cb }} ; INC LR4 1 ; BLT.S LR4 {{ cr.nm2 }} {{ label }}_pipe ;;
{{ label }}_last:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BEQ LR0 CR0 {{ label }}_store ;;
{{ label }}_single:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{{ label }}_store:
 {% if nextlabel == 'HALT' %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; HALT ;;
 {% else %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR3 1 ; {{ nextlabel }} ;;
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; BEQ CR0 {{ cr.cbm1 }} last ;;
full:
 {{ mean(cr.valid, 'full_block', 'BLT.S LR3 ' ~ cr.cbm2 ~ ' full') }}
last:
 {{ mean(cr.lastv, 'last_block', 'HALT') }}
