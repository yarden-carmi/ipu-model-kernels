{% if broadcast == 'scalar' and out0_d1 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SUB LR3 LR0 CR1 ;;
    SET LR4 CR1 ; LD.MULT R1 LR0 {{ cr.bias }} ;;
    SET LR5 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR6 {{ cr.limit }} ; SET LR7 {{ cr.one128 }} ;;
{% if numel > 1 %}
fast:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR6 fast ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; HALT ;;
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if broadcast == 'scalar' %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SUB LR2 LR0 CR1 ;;
    SET LR3 CR0 ;;
group:
    SET LR4 CR1 ;;
{% if out0_d1 > 128 %}
chunk:
    {{ row('CR15') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.chunks }} chunk ;;
{% endif %}
    {{ row(cr.tail) }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
{% endif %}
