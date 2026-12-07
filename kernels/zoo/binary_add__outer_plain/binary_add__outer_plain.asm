    INC LR3 128 ;;
{% if (out0_d1 + 127) // 128 <= 32 %}
{% macro chunk(last) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if last %}{{ cr.last_ds }}{% else %}{{ cr.tail }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; {% if last %}SET LR2 LR0{% else %}INC LR2 1{% endif %} ;;
{% endmacro %}
loop:
{% for i in range((out0_d1 + 127) // 128) %}
    {{ chunk(i == (out0_d1 + 127) // 128 - 1) }}
{% endfor %}
    BLT.S LR1 {{ cr.total }} loop ;;
    HALT ;;
{% else %}
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.in1 }} ; SET LR4 LR1 ;;
    BLT.S LR2 {{ cr.last }} full ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; SET LR2 LR0 ;;
    BLT.S LR1 {{ cr.total }} loop ;;
    HALT ;;
{% endif %}
full:
    MULT.VE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR1 {{ cr.total }} loop ;;
    HALT ;;
