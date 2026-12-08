{% macro row(ds, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
pair:
{% if out0_d1 // 128 %}
{% if out0_d1 // 128 <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range(out0_d1 // 128) %}
    {{ row(cr.tail, not loop.last or out0_d1 % 128 != 0) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
full:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ row(cr.tail, false) }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.fullrows }} full ;;
{% endif %}
{% endif %}
{% if out0_d1 % 128 %}
{% if out0_d1 // 128 == 0 or out0_d1 // 128 > 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
    {{ row(cr.partial, false) }}
{% endif %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.pairs }} pair ;;
    HALT ;;
