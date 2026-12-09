{% macro copy(ds) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
{% if in0_d1 <= 128 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
row_fast:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.row_limit }} row_fast ;;
{% else %}
row:
{% if in0_d1 // 128 > 0 %}
    SET LR4 CR0 ;;
full:
    {{ copy(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_limit }} full ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ copy(cr.width_tail) }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.row_limit }} row ;;
{% endif %}
    HALT ;;
