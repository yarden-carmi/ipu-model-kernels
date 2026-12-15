{# Scale each spatial sample before accumulating, keeping sums in ACC until the final store. #}
{% macro mean(ds, label, more=false) %}
 {% if n > 1 %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR5 LR2 {{ cr.cb }} ; SET LR4 CR1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
 {% endif %}
 {% if n > 2 %}
{{ label }}_pipe:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {% if in0_d1 <= 128 %}INC LR5 1{% else %}ADD LR5 LR5 {{ cr.cb }}{% endif %} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR4 1 ; BLT.S LR4 {{ cr.nm2 }} {{ label }}_pipe ;;
 {% endif %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if n == 1 %}.FIRST{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if more %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% else %} ; HALT{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
 {% if in0_d1 > 128 %}
full:
 {{ mean(cr.valid, 'full_block', true) }}
 SET LR2 LR3{% if in0_d1 > 256 %} ; BLT.S LR3 {{ cr.cbm1 }} full{% endif %} ;;
 {% endif %}
 {{ mean(cr.lastv, 'last_block') }}
