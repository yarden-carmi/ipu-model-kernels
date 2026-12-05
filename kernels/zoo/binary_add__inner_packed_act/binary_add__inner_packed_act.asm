{% macro row(m, last=false, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ m }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ m }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ m }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; {% if last %}HALT{% else %}LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 {% if branch %}; INC LR7 1 ; BLT.S LR7 {{ cr.channel_bound }} loop{% endif %}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 {{ cr.store_start }} ;;
{% if out0_d2 % pack == 0 %}
{% if rows > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.loop_bound }} loop ;;
{% endif %}
    {{ row(cr.full_mask, true) }}
{% else %}
{% if out0_d1 * out0_d0 > 1 %}
loop:
{% for i in range(per_channel) %}
    {{ row(cr.tail_mask if i == per_channel - 1 else cr.full_mask, false, i == per_channel - 1) }}
{% endfor %}
{% endif %}
{% for i in range(per_channel) %}
    {{ row(cr.tail_mask if i == per_channel - 1 else cr.full_mask, i == per_channel - 1) }}
{% endfor %}
{% endif %}
