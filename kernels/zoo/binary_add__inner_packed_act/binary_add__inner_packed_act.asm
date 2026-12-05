{% macro row(mask, next) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; INC LR6 1 {% if next %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ;;
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for i in range((out0_d2 + 1) // 2) %}
    {{ row(cr.tail if (out0_d2 % 2 and i == out0_d2 // 2) else cr.valid, i + 1 < (out0_d2 + 1) // 2) }}
{% endfor %}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.channels }} channel ;;
    HALT ;;
