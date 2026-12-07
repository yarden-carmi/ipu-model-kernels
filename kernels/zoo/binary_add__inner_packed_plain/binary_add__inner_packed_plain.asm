{% if out0_d2 % 2 == 0 and out0_d3 <= 64 %}
{% macro fast(final=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if final %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} fast_row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 2) > 1 %}
fast_row:
    {{ fast() }}
{% endif %}
    {{ fast(true) }}
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
channel:
    SET LR7 CR0 ;;
{% if out0_d2 // 2 > 0 %}
group:
    {{ row(cr.tail) }}
{% if out0_d3 > 64 %}
    {{ row(cr.second) }}
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{ cr.width }} group ;;
{% endif %}
{% if out0_d2 % 2 %}
last_group:
    {{ row(cr.pair_limit) }}
{% if out0_d3 > 64 %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endif %}
{% endif %}
channel_end:
    INC LR6 1 ; BLT.S LR6 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
