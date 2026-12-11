{% macro copy(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
{% if in0_d3 <= 128 %}
    DEC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if in0_d0 * in0_d1 * in0_d2 > 1 %}
plane_fast:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.copy_pipeline_limit }} plane_fast ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
plane:
    {% if in0_d3 // 128 %}
    SET LR4 CR0 ;;
chunk:
    {{ copy(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_single_limit }} chunk ;;
    {% endif %}
    {% if in0_d3 % 128 %}{{ copy(cr.single_tail) }}{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.copy_plane_limit }} plane ;;
{% endif %}
    HALT ;;
