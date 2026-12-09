{% macro row(ds, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ;;
{% if (in0_d2 * 2) % 128 == 0 %}
flat_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.flat_limit }} flat_loop ;;
{% else %}
    SET LR4 CR0 ;;
group_loop:
{% for i in range((in0_d2 * 2 + 127) // 128) %}
    {{ row(cr.normal_tail if loop.last else cr.active, loop.last) }}
{% endfor %}
{% endif %}
    HALT ;;
