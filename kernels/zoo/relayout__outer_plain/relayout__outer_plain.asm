{% macro copy(ds, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR3 1 ; BLT.S LR3 {{ cr.row_limit if in0_d1 % 128 == 0 else cr.planes_limit }} plane {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
plane:
{% if in0_d1 % 128 == 0 %}
    {{ copy(cr.active, true) }}
{% else %}
{% if in0_d1 > 128 %}
    SET LR4 CR0 ;;
full:
    {{ copy(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.loop_limit }} full ;;
{% endif %}
    {{ copy(cr.final_tail, true) }}
{% endif %}
    HALT ;;
