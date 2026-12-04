{% macro add(mask, previous, last, b) %}
    LD.MULT R0 LR1 {{ cr.in0 }} {% if previous %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% endif %} ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR4 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ; SET LR5 LR2 ; INC LR2 1 ;;
    {% if last %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; ADD LR1 LR1 {{ cr.step }} ; INC LR3 1 ; BLT.S LR3 {{ cr.token_limit }} token_{{ b }} ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR4 128 ;;
{% for b in range(out0_d0) %}
    SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR1 {{ b * ((out0_d2 + 127) // 128) }} ;;
token_{{ b }}:
{% for c in range((out0_d2 + 127) // 128) %}
    {{ add(cr.tail ~ '.L' if c == (out0_d2 + 127) // 128 - 1 else 'CR15.L', c > 0, c == (out0_d2 + 127) // 128 - 1, b) }}
{% endfor %}
{% endfor %}
    HALT ;;
