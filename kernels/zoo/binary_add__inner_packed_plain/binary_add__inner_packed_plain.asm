{% set w = in0_d3 %}
{% set chunks = (w + 127) // 128 %}
{% macro rows(count) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR5 CR0 ;;
{% for s in range(count) %}
{% for k in range(chunks) %}
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; INC LR5 {{ (s * w + k * 128) % 128 }} ; SET LR7 LR3 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR3 1 ; SET LR5 CR0 {% if k+1 < chunks or s+1 == count or ((s+1)*w)//128 != (s*w+k*128)//128 %}; INC LR1 1 {% if k+1 < chunks or s+1 < count %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ;;
channel:
{% if in0_d2 // 4 > 0 %}
    SET LR6 CR0 ;;
group:
    {{ rows(4) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.group_limit }} group ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{ rows(in0_d2 % 4) }}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
    HALT ;;
