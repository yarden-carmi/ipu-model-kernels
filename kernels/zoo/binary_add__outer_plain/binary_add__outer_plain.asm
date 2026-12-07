{% if (out0_d1 + 127) // 128 <= 32 and in1_d0 == 1 %}
{% macro chunk(i, last) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 {% if last %}; INC LR4 1 ; BLT.S LR4 {{ cr.columns }} outer{% endif %} ;;
{% endmacro %}
    SET LR2 {{ cr.minus_one }} ;;
outer:
    SET LR3 LR0 ;;
{% for i in range((out0_d1 + 127) // 128) %}
    {{ chunk(i, loop.last) }}
{% endfor %}
    HALT ;;
{% else %}
    SET LR1 LR0 ; SET LR2 LR0 ; SET LR4 LR0 ;;
outer:
    SET LR3 LR0 ;;
inner:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR3 1 ;;
    {% if out0_d1 % 128 %}
    BLT.S LR3 {{ cr.chunks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B next ;;
full_store:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
next:
    INC LR1 1 ; INC LR2 1 ; BLT.S LR3 {{ cr.chunks }} inner ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.columns }} outer ;;
    HALT ;;
{% endif %}
