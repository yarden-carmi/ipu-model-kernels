{# Packed pairs: load the two rows surrounding each 128-lane window. #}
{% macro row(slot) %}
{% for j in range((in0_d3 + 127) // 128) %}
{% set off = slot * in0_d3 + j * 128 %}
    SET LR4 LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if off // 128 %}INC LR4 {{ off // 128 }} ; {% endif %}LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
{% if off % 128 + [128, in0_d3 - j * 128] | min > 128 %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR8 ;;
{% endif %}
    MULT.RC.VV {% if off % 128 %}LR9{% else %}LR0{% endif %} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if j == (in0_d3 - 1) // 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR6 LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 128 ; INC LR9 {{ in0_d3 % 128 }} ;;
channel:
    SET LR3 CR0 ;;
{% if in0_d2 // 2 > 0 %}
pair:
    {{ row(0) }}
    {{ row(1) }}
    ADD LR2 LR2 {{ cr.in1step }} ; INC LR3 1 ; BLT.S LR3 {{ cr.pairlast }} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{ row(0) }}
    ADD LR2 LR2 {{ cr.in1step }} ;;
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{ cr.channellast }} channel ;;
    HALT ;;
