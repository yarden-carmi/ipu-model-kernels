{% macro row(mask, prefetch=true, loop=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {% if loop %}; INC LR2 1 ; BLT.S LR2 {{ lr.outer_limit }} fast_outer{% endif %} ;;
{% endmacro %}
{% if out0_d3 <= 256 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
fast_outer:
{% if out0_d3 > 128 %}
    {{ row(cr.full) }}
{% endif %}
    {{ row(cr.tail, true, true) }}
{% endif %}
{% if out0_d3 > 128 %}
    {{ row(cr.full) }}
{% endif %}
    {{ row(cr.tail, false) }}
    HALT ;;
{% else %}
outer:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d3 > 128 %}
    SET LR3 CR0 ;;
inner:
    {{ row(cr.full) }}
    INC LR3 1 ; BLT.S LR3 {{ lr.inner_limit }} inner ;;
{% endif %}
    {{ row(cr.tail, false) }}
    INC LR2 1 ; BLT.S LR2 {{ lr.outer_limit }} outer ;;
    HALT ;;
{% endif %}
