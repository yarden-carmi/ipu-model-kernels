{% macro gather(first) %}
    LD.MULT R0 LR1 {{ cr.in0 }} {% if not first %}; ADDBI LRD6 {{ in0_d3 // 4 }}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8 - in0_d3 // 4 }} ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
channel:
    SET LR4 {{ cr.slo }} ; SET LR5 {{ cr.shi }} ;;
{% for b in range(4) %}
    SET LR1 LR8 ;;
{% for chunk in range((out0_d1 + 127) // 128) %}
    SET LR6 {{ cr.dlo }} ; SET LR7 {{ cr.dhi }} ;;
{% for r in range(((in0_d2 - chunk * (128 // (in0_d3 // 4))) if in0_d2 - chunk * (128 // (in0_d3 // 4)) < (128 // (in0_d3 // 4)) else (128 // (in0_d3 // 4)))) %}
    {{ gather(r == 0) }}
{% endfor %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if chunk == (out0_d1 - 1) // 128 else 'CR15' }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
    ADDBI LRD4 1 ;;
{% endfor %}
    SET LR8 LR1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
    HALT ;;
