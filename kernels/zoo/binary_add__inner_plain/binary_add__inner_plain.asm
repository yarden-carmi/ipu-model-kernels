{% if broadcast == 'none' and out0_d3 % 128 == 0 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 * (out0_d3 // 128) > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
{% if broadcast == 'scalar' %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; INC LR8 128 ;;
{% endif %}
{% macro row(mask) %}
{% if broadcast == 'scalar' %}
    MULT.EE LR8 {{ cr.three }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endif %}
{% endmacro %}
group:
{% set n = (out0_d3 + 127) // 128 %}
{% if n <= 32 %}
{% for i in range(n) %}
    {{ row(cr.tail ~ '.L' if loop.last else 'CR15.L') }}
{% endfor %}
{% else %}
    SET LR2 CR0 ;;
row:
    {{ row('CR15.L') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.loop_limit }} row ;;
    {{ row(cr.tail ~ '.L') }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_limit }} group ;;
    HALT ;;
{% endif %}
