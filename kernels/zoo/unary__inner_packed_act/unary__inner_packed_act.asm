{% macro row(ds, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop{% endif %} ;;
{% endmacro %}
{% if in0_d0 == 1 and (in0_d3 * 2) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ;;
flat_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.flat_limit }} flat_loop ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
channel_loop:
    SET LR5 CR0 ; SET LR7 LR6 ;;
batch_loop:
    SET LR1 LR7 ; SET LR4 CR0 ;;
    DEC LR1 1 ;;
group_loop:
{% set nrows = (in0_d3 * 2 + 127) // 128 %}
{% for i in range(nrows) %}
    {{ row(cr.normal_tail if i == nrows - 1 else cr.active, i == nrows - 1) }}
{% endfor %}
    ADD LR7 LR7 {{ cr.batch_stride }} ; INC LR5 1 ; BLT.S LR5 {{ cr.batch_limit }} batch_loop ;;
    ADD LR6 LR6 {{ cr.plane_rows }} ; INC LR3 1 ; BLT.S LR3 {{ cr.channel_limit }} channel_loop ;;
    HALT ;;
{% endif %}
