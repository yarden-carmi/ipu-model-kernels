{% macro group(last, pipelined=false) %}
{% for chunk in range((3 * out0_d3 + 127) // 128) %}
{% if not pipelined %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr['n' ~ chunk] if last else cr['m' ~ chunk]) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if pipelined and (not last or chunk < (3 * out0_d3 + 127) // 128 - 1) %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
plane:
{% if (out0_d2 + 2) // 3 <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for g in range((out0_d2 + 2) // 3) %}
    {{ group(g == (out0_d2 + 2) // 3 - 1, true) }}
{% endfor %}
{% else %}
    SET LR7 CR1 ;;
group:
    {{ group(false) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.groups }} group ;;
    {{ group(true) }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.planes }} plane ;;
    HALT ;;
