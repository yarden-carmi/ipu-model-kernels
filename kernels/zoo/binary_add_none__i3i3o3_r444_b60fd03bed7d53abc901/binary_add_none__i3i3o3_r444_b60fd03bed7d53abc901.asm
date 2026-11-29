{% macro add_store(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6
{%- endmacro %}
{% set plane = out0_d0 * out0_d2 * out0_d3 %}
{# Whole physical rows can use the fork's pipelined linear traversal. #}
{% if plane % 128 == 0 %}
    SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d1 * (plane // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    {{ add_store('CR15.L') }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    {{ add_store('CR15.L') }} ; HALT ;;
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ;;
    {{ add_store(mask) }} ;;
{% endmacro %}
channel:
{% if plane > 128 %}
    SET LR3 CR0 ;;
full:
    {{ row('CR15.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.full_limit }} full ;;
{% endif %}
    {{ row(cr.tail ~ '.L') }}
{% if out0_d1 > 1 %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
{% endif %}
    HALT ;;
{% endif %}
