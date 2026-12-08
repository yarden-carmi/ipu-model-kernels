{% macro row(mask, last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 {% if last %}; INC LR8 1{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% if last %}; BLT.S LR8 {{ cr.planes }} plane{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
plane:
{% if out0_d3 % 2 == 0 and (out0_d3 // 2) <= 32 %}
{% for g in range(out0_d3 // 2) %}
{% for i in range((out0_d2 * 2 + 127) // 128) %}
    {{ row(cr.store_mask if i == 0 else cr.mask_second, g == (out0_d3 // 2) - 1 and i == ((out0_d2 * 2 + 127) // 128) - 1) }}
{% endfor %}
{% endfor %}
{% else %}
    SET LR7 CR0 ;;
group:
    INC LR7 1 ;;
{% if out0_d3 % 2 %}
    BEQ LR7 {{ cr.groups }} tail ;;
{% endif %}
{% for i in range((out0_d2 * 2 + 127) // 128) %}
    {{ row(cr.store_mask if i == 0 else cr.mask_second) }}
{% endfor %}
    BLT.S LR7 {{ cr.groups }} group ;;
{% if out0_d3 % 2 %}
    B next_plane ;;
tail:
{% for i in range((out0_d2 * 2 + 127) // 128) %}
    {{ row(cr.mask_tail if i == 0 else cr.mask_tail_second) }}
{% endfor %}
next_plane:
{% endif %}
{% endif %}
{% if not (out0_d3 % 2 == 0 and (out0_d3 // 2) <= 32) %}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.planes }} plane ;;
{% endif %}
    HALT ;;
