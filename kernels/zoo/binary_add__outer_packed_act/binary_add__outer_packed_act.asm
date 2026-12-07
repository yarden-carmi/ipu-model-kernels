{% set pack = [1, 128 // out0_d2] | max %}
{% set groups = (out0_d3 + pack - 1) // pack %}
{% macro row(mask, next=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; INC LR6 1 {% if next %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% if groups <= 32 and out0_d2 <= 128 %}
{% macro fastrow(mask, next, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; INC LR6 1 {% if next %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %}{% if branch %} ; INC LR8 1 ; BLT.S LR8 {{ cr.unrolled_channel_bound }} fast_channel{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 {{ cr.store_start }} ;;
{% if out0_d0 * out0_d1 > 1 %}
fast_channel:
{% for g in range(groups) %}
    {{ fastrow(cr.tail_mask if g == groups - 1 else cr.store_mask, true, g == groups - 1) }}
{% endfor %}
{% endif %}
{% for g in range(groups) %}
    {{ fastrow(cr.tail_mask if g == groups - 1 else cr.store_mask, g != groups - 1) }}
{% endfor %}
    HALT ;;
{% else %}
    SET LR6 {{ cr.store_start }} ;;
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if groups > 1 %}
    SET LR7 CR0 ;;
group:
    {{ row(cr.store_mask, true) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.group_bound }} group ;;
{% endif %}
    {{ row(cr.tail_mask) }}
    INC LR8 1 ; BLT.S LR8 {{ cr.channel_bound }} channel ;;
    HALT ;;
{% endif %}
