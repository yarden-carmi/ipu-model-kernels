{# Gather a packed group of spatial rows for each channel. #}
{% macro gather(label, count, mask) %}
    SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
{% if count > 1 %}
{{ label }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR1 LR1 {{ cr.stride }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR7' if count == 64 else cr.tail ~ '.H' }} {{ label }} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR1 LR1 {{ cr.stride }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; DEC LR4 1 ;;
channel:
    SET LR1 LR8 {% if in0_d1 // 64 > 32 %}; SET LR6 CR0{% endif %} ;;
{% if in0_d1 // 64 %}
{% for i in range(in0_d1 // 64 if in0_d1 // 64 <= 32 else 1) %}
{% if in0_d1 // 64 > 32 %}group:{% endif %}
    {{ gather('gather_' ~ i, 64, cr.full ~ '.L') }}
{% if in0_d1 // 64 > 32 %}
    INC LR6 1 ; BLT.S LR6 {{ cr.full_limit }} group ;;
{% endif %}
{% endfor %}
{% endif %}
{% if in0_d1 % 64 %}
    {{ gather('tail_gather', in0_d1 % 64, cr.tail ~ '.L') }}
{% endif %}
    INC LR5 1 ; INC LR9 1 ; BLT.S LR5 LR10 no_carry ;;
    SET LR5 CR0 ; INC LR8 1 ;;
no_carry:
    BLT.S LR9 {{ cr.groups }} channel ;;
    HALT ;;
