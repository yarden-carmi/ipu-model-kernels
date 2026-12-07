{% macro row(mask, last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if not last %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro channel(last=false) %}
{% set n = ((out0_d2 * out0_d3 + 255) // 256) * 2 %}
{% for i in range(n) %}
    {{ row(cr.mask if (i + 1) * 128 <= out0_d2 * out0_d3 else (cr.tail if i * 128 < out0_d2 * out0_d3 else cr.empty), last and i == n - 1) }}
{% endfor %}
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 > 1 %}
channel:
    {{ channel() }}
    INC LR7 1 ; BLT.S LR7 {{ cr.channel_loop }} channel ;;
{% endif %}
    {{ channel(true) }}
    HALT ;;
