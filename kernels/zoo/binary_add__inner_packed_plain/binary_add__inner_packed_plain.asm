{% macro row(mask, prefetch=true) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
outer:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d1 > 4 %}
    SET LR3 CR0 ;;
groups:
    {{ row(cr.m0) }}
    {{ row(cr.m1) }}
    {{ row(cr.m2) }}
    {{ row(cr.m3) }}
    INC LR3 1 ; BLT.S LR3 {{ lr.group_limit }} groups ;;
{% endif %}
    {{ row(cr.t0) }}
    {{ row(cr.t1) }}
    {{ row(cr.t2) }}
    {{ row(cr.t3, false) }}
    INC LR2 1 ; BLT.S LR2 {{ lr.outer_limit }} outer ;;
    HALT ;;
