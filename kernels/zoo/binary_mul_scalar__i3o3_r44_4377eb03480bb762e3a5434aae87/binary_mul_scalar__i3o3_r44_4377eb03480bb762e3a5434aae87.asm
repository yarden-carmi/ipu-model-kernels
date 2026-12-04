{% macro row(v, load=true, branch=false) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{ v }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ v }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if load %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 {% endif %}; INC LR1 1 {% if branch %}; BLT.S LR1 {{ cr.limit }} loop {% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 {{ cr.minus_one }} ;;
 LD.MULT R0 LR0 {{ cr.operand }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR2 CR0 ;;
 BGE.S LR1 {{ cr.limit }} last ;;
loop:
 {{ row(cr.full) }}
 {{ row(cr.full) }}
 {{ row(cr.tail, branch=true) }}
last:
 {{ row(cr.full) }}
 {{ row(cr.full) }}
 {{ row(cr.tail, load=false) }}
 HALT ;;
