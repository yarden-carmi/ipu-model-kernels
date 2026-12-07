    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if broadcast == 'scalar' %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; SET LR1 CR0 ;;
{% endif %}
    INC LR2 128 ;;
{% macro chunk(mask) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 {% if broadcast != 'scalar' %}; LD.MULT R1 LR1 {{ cr.operand }}{% endif %} ;;
{% if broadcast != 'scalar' %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% else %}
    MULT.EE LR2 {{ cr.half }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
outer:
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for i in range((in0_d2 + 127) // 128) %}
    {{ chunk(cr.tail ~ '.L' if loop.last else 'CR15.L') }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
inner:
    {{ chunk('CR15.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.fullchunks }} inner ;;
    {{ chunk(cr.tail ~ '.L') }}
{% endif %}
    BLT.S LR4 {{ cr.last }} outer ;;
    HALT ;;
