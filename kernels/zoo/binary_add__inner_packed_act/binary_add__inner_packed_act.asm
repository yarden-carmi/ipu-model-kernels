{% set n = (in0_d2 + (128 // in0_d3) - 1) // (128 // in0_d3) %}
{% macro row(mask, last=false, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; {% if last %}HALT{% else %}LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 {% if branch %}; INC LR7 1 ; BLT.S LR7 {{ cr.channel_bound }} loop{% endif %}{% endif %} ;;
{% endmacro %}
    {# LR0 and LR5 are zero at reset, including for the first load. #}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 {{ cr.store_start }} ;;
{% if in0_d1 * in0_d0 > 1 %}
loop:
{% for i in range(n) %}
    {{ row(cr.tail_mask if i == n - 1 else cr.full_mask, branch=(i == n - 1)) }}
{% endfor %}
{% endif %}
{% for i in range(n) %}
    {{ row(cr.tail_mask if i == n - 1 else cr.full_mask, last=(i == n - 1)) }}
{% endfor %}
