{# Unpack groups of four spatial rows into individually padded rows. #}
{% macro row(h) %}
{% for c in range((in0_d3 + 127) // 128) %}
{% set offset = h * in0_d3 + c * 128 %}
{% set shift = offset % 128 %}
    SET LR3 LR1 ;;
    INC LR3 {{ offset // 128 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if shift %}
    INC LR3 1 ; SET LR7 CR0 ;;
    INC LR7 {{ shift }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR6 ;;
{% endif %}
    MULT.RC.VE {% if shift %}LR7{% else %}LR0{% endif %} CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail if loop.last else cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR4 CR0 ;;
    INC LR6 127 ;;
    INC LR6 1 ;;
plane:
    SET LR5 CR0 ;;
{% if in0_d2 >= 4 %}
group:
{% for h in range(4) %}
    {{ row(h) }}
{% endfor %}
    ADD LR1 LR1 {{ cr.group_step }} ; INC LR5 1{% if in0_d2 // 4 > 1 %} ; BLT.S LR5 {{ cr.full_group_limit }} group{% endif %} ;;
{% endif %}
{% for h in range(in0_d2 % 4) %}
    {{ row(h) }}
{% endfor %}
{% if in0_d2 % 4 %}
    ADD LR1 LR1 {{ cr.group_step }} ;;
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.plane_limit }} plane ;;
    HALT ;;
