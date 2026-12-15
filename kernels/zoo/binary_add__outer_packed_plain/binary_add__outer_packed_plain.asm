{% macro add(mask, prefetch=false, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {% if branch %}; INC LR2 1 ; BLT.S LR2 {{ cr.groups }} inner{% endif %} ;;
{% endmacro %}
outer:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (out0_d3 - 1) // ([1, 128 // out0_d1] | max) <= 32 %}
{% for i in range((out0_d3 - 1) // ([1, 128 // out0_d1] | max)) %}
    {{ add(cr.mask, true) }}
{% endfor %}
{% else %}
    SET LR2 CR0 ;;
inner:
    {{ add(cr.mask, true, true) }}
{% endif %}
    {{ add(cr.last) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.limit }} outer ;;
    HALT ;;
