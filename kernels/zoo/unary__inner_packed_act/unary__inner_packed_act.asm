{% macro row(ds, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; BLT.S LR2 {{ cr.flat_limit }} flat_loop {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ;;
flat_loop:
{% for i in range((4 * in0_d3 + 127) // 128) %}
    {{ row(cr.packed_tail if loop.last else cr.active, loop.last) }}
{% endfor %}
    HALT ;;
