{% macro row(ds, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; BLT.S LR2 {{ cr.last }} flat_loop {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
flat_loop:
{% if (in0_d3 + 127) // 128 > 32 %}
    SET LR3 CR0 ;;
full_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.copy_full_limit }} full_loop ;;
    {{ row(cr.single_tail, true) }}
{% else %}
{% for i in range((in0_d3 + 127) // 128) %}
    {{ row(cr.single_tail if loop.last else cr.active, loop.last) }}
{% endfor %}
{% endif %}
    HALT ;;
