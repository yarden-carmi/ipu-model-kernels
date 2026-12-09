{% macro group(mask, tag, count, limit) %}
    {% if count > 1 %}
    SET LR3 CR0 ;;
more_{{ tag }}:
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; INC LR0 1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ limit }} more_{{ tag }} ;;
    {% endif %}
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; INC LR0 1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
plane:
    SET LR5 CR0 ;;
    {% if (in0_d2 + 3) // 4 > 1 %}
groups:
    {{ group(cr.copy_regular_tail, 'regular', (in0_d3 * 4 + 127) // 128, cr.copy_group_last) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.copy_groups_last }} groups ;;
    {% endif %}
    {% set final_rows = (in0_d3 * ((in0_d2 - 1) % 4 + 1) + 127) // 128 %}
    {% set extra_rows = (in0_d3 * 4 + 127) // 128 - final_rows %}
    {{ group(cr.final_tail4, 'final', final_rows, cr.copy_final_last) }}
    {% if extra_rows > 0 %}
    SET LR3 CR0 ;;
padding:
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; INC LR0 1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.copy_padding_last }} padding ;;
    {% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.plane_last }} plane ;;
    HALT ;;
