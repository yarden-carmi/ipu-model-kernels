{% set width = (out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3) %}
{% if width <= 32 %}
{% macro add(mask, load_next) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if load_next %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR7 CR0 ;;
{% if out0_d0 * out0_d1 > 1 %}
channel:
{% for i in range(width) %}
    {{ add(cr.tail if i == width - 1 else cr.full, true) }}
{% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.channel_limit }} channel ;;
{% endif %}
{% for i in range(width) %}
    {{ add(cr.tail if i == width - 1 else cr.full, i != width - 1) }}
{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.width }} ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR2 CR1 tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR2 1 ; B next ;;
tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 {{ cr.width }} ;;
next:
    INC LR1 1 ; BLT.S LR1 {{ cr.last }} row ;;
    HALT ;;
{% endif %}
