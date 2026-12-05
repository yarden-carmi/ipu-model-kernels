{% set width = (out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3) %}
{% if width <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
plane:
{% for i in range(width) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if i == width - 1 %}{{ cr.tail }}{% else %}{{ cr.regular }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 {% if i < width - 1 %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    BLT.S LR1 {{ cr.rows }} more ;;
    HALT ;;
more:
    LD.MULT R0 LR1 {{ cr.in0 }} ; B plane ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR2 1 ;;
    BEQ LR2 {{ cr.width }} last ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.regular }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    B next ;;
last:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ;;
next:
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
{% endif %}
