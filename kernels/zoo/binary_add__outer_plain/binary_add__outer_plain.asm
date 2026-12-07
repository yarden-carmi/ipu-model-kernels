{% macro row(last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not last %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }}{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if not last %}; BLT.S LR3 LR7 loop{% endif %} ;;
{% endmacro %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR2 {% if i > 0 %}; INC LR2 1 {% endif %};;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.mask }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR6 128 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR1 {{ cr.minus_one }} ;;
{% if rows > 1 %}
loop:
    {{ row() }}
{% endif %}
    {{ row(true) }}
    HALT ;;
