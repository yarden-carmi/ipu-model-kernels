{% set pack = [3, 128 // out0_d3] | min %}
{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR4 {{ cr.minus_one }} ;;
channel:
{% if out0_d2 // pack > 0 %}
    SET LR7 CR0 ;;
group:
    {{ row(cr.tail) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.width }} group ;;
{% endif %}
{% if out0_d2 % pack %}
    {{ row(cr.pair_limit) }}
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.channels }} channel ;;
    HALT ;;
