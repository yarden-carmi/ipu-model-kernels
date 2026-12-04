{% macro part(last) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if not last %}; INC LR3 32{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.minus_one }} ; SET LR2 CR0 ;;
loop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
    {{ part(false) }}
    {{ part(false) }}
    {{ part(false) }}
    {{ part(true) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} loop ;;
    HALT ;;
