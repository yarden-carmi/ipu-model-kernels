{% macro item(i) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
{% if i % 2 %}
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
{% endif %}
{% if i % 9 % 2 %}
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.half }}.L {{ cr.qf_in1 }}.L ; ACC.ADD
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.half }}.L {{ cr.qf_in1 }}.L ; ACC.ADD
{% endif %}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if i % 2 == 1 %}; INC LR1 1 {% endif %}{% if i % 9 % 2 == 1 or i % 9 == 8 %}; INC LR2 1 {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.minus_one }} ; SET LR8 {{ cr.sixtyfour }} ; SET LR4 CR0 ;;
outer:
{% if out0_d2 // 18 > 0 %}
    SET LR5 CR0 ;;
blocks:
{% for i in range(18) %}{{ item(i) }}{% endfor %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.blocks }} blocks ;;
{% endif %}
{% for i in range(out0_d2 % 18) %}{{ item(i) }}{% endfor %}
{% if out0_d2 % 2 %}    INC LR1 1 ;;{% endif %}
{% if out0_d2 % 9 != 0 and out0_d2 % 9 % 2 == 1 %}    INC LR2 1 ;;{% endif %}
{% if out0_d2 % 9 != 0 %}    INC LR2 {{ 5 - ((out0_d2 % 9 + 1) // 2) }} ;;{% endif %}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.outer }} outer ;;
    HALT ;;
