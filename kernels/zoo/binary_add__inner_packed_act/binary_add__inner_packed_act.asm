{% macro row(mask, last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 {% if last %}; INC LR8 1{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% if last %}; BLT.S LR8 {{ cr.planes }} plane{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
plane:
{% for g in range((out0_d2 + 3) // 4) %}
{% for i in range(2 * ((out0_d3 * 4 + 255) // 256)) %}
{% set tail = (g == out0_d2 // 4 and out0_d2 % 4 != 0) %}
    {{ row((cr.mask_tail if i == 0 else cr.mask_tail_second) if tail else (cr.store_mask if i == 0 else cr.mask_second), g == (out0_d2 + 3) // 4 - 1 and i == 2 * ((out0_d3 * 4 + 255) // 256) - 1) }}
{% endfor %}
{% endfor %}
    HALT ;;
