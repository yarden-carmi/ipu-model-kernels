{% macro row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
plane:
{% if out0_d3 % 4 == 0 and (out0_d3 // 4) <= 32 %}
{% for g in range(out0_d3 // 4) %}
{% for i in range((out0_d2 * 4 + 127) // 128) %}
    {{ row(cr.store_mask if i == 0 else cr.mask_second) }}
{% endfor %}
{% endfor %}
{% else %}
    SET LR7 CR0 ;;
group:
{% if out0_d3 % 4 %}
    INC LR7 1 ;;
    BEQ LR7 {{ cr.groups }} tail ;;
{% else %}
    INC LR7 1 ;;
{% endif %}
{% for i in range((out0_d2 * 4 + 127) // 128) %}
    {{ row(cr.store_mask if i == 0 else cr.mask_second) }}
{% endfor %}
    BLT.S LR7 {{ cr.groups }} group ;;
{% if out0_d3 % 4 %}
    BEQ CR0 CR0 next_plane ;;
tail:
{% for i in range((out0_d2 * 4 + 127) // 128) %}
    {{ row(cr.mask_tail if i == 0 else cr.mask_tail_second) }}
{% endfor %}
next_plane:
{% endif %}
{% endif %}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.planes }} plane ;;
    HALT ;;
