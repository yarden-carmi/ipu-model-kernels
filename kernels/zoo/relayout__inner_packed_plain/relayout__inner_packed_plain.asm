{% macro copy(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% if in0_d2 % 2 == 0 and (2 * in0_d3) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 1) // 2) * ((2 * in0_d3 + 127) // 128) > 1 %}
fast:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.copy_rows_last }} fast ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 CR0 ;;
plane:
    SET LR4 CR0 ;;
{% if (in0_d2 + 1) // 2 > 1 %}
group:
    SET LR5 CR0 ;;
    {% if (2 * in0_d3 + 127) // 128 > 1 %}
full:
    {{ copy(cr.active) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.full_count_last }} full ;;
    {% endif %}
    {{ copy(cr.regular_mask) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.group_last }} group ;;
{% endif %}
    SET LR5 CR0 ;;
{% if (in0_d3 * ((in0_d2 - 1) % 2 + 1) + 127) // 128 > 1 %}
final_full:
    {{ copy(cr.active) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.final_count_last }} final_full ;;
{% endif %}
    {{ copy(cr.final_mask) }}
{% if (2 * in0_d3 + 127) // 128 > (in0_d3 * ((in0_d2 - 1) % 2 + 1) + 127) // 128 %}
    SET LR5 CR0 ;;
padding:
    {{ copy(cr.zero_mask) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.padding_last }} padding ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_last }} plane ;;
{% endif %}
    HALT ;;
