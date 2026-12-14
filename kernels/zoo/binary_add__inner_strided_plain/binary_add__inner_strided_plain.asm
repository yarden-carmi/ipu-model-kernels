{% macro facet(first, last) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; {% if first %}SET LR7 LR9{% else %}ADD LR7 LR7 {{ cr.step }}{% endif %} {% if last %}; INC LR8 1 ; INC LR9 1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if last %}; BLT.S LR8 {{ cr.i_minus }} outer{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in1_d2 > 1 %}
outer:
{% for h in range(in1_d1) %}
    {{ facet(h == 0, h == in1_d1 - 1) }}
{% endfor %}
{% endif %}
{% for h in range(in1_d1 - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; {% if h == 0 %}SET LR7 LR9{% else %}ADD LR7 LR7 {{ cr.step }}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; {% if in1_d1 > 1 %}ADD LR7 LR7 {{ cr.step }}{% else %}SET LR7 LR9{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    HALT ;;
