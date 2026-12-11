{# The packed input layout matches the required output layout, avoiding a
   padded-to-packed lane rearrangement and its extra loads and multiplies. #}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; INC LR8 128 ;;
{% macro row(mask, last=false) %}
    MULT.EE LR8 {{ cr.three }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if last %}; INC LR3 1 ; BLT.S LR3 {{ cr.group_limit }} group{% endif %} ;;
{% endmacro %}
group:
{% set n = (4 * out0_d3 + 127) // 128 %}
{% if n <= 32 %}
{% for i in range(n) %}
    {{ row(cr.tail ~ '.L' if loop.last else 'CR15.L', loop.last) }}
{% endfor %}
{% else %}
    SET LR2 CR0 ;;
row:
    {{ row('CR15.L') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.loop_limit }} row ;;
    {{ row(cr.tail ~ '.L', true) }}
{% endif %}
    HALT ;;
