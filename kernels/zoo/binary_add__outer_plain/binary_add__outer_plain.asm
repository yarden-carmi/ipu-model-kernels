{% macro columns(label, limit) %}
    LD.MULT R1 LR5 {{ cr.in1 }} ; SET LR3 CR0 ;;
    INC LR3 128 ; INC LR5 1 ;;
{{ label }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range((in0_d1 + 127) // 128) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if i == (in0_d1 + 127) // 128 - 1 %}{{ cr.tail }}{% else %}CR15{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if i < (in0_d1 + 127) // 128 - 1 %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ limit }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
{% if in0_d2 // 128 > 0 %}
block:
    {{ columns('column', cr.full_limit) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.full_blocks }} block ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ columns('column_tail', cr.tail_limit) }}
{% endif %}
    HALT ;;
