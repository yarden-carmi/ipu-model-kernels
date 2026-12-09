{% macro row(ds, load=true) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if load %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% endif %} ;;
{% endmacro %}
{% set n = (8 * in0_d3 + 127) // 128 %}
{% set padded = ((8 * in0_d3 + 511) // 512) * 4 %}
{% macro group_rows() %}
{% for i in range(n) %}
    {{ row(cr.packed_tail if loop.last else cr.active) }}
{% endfor %}
{% for i in range(padded - n) %}
    {{ row(cr.zero, false) }}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    SET LR4 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR6 LR4 ;;
batch:
    SET LR1 LR6 ; SET LR7 CR0 ;;
    DEC LR1 1 ;;
group:
{% if in0_d2 // 8 <= 32 and (in0_d2 // 8) * padded <= 128 %}
{% for i in range(in0_d2 // 8) %}
    {{ group_rows() }}
{% endfor %}
{% else %}
    {{ group_rows() }}
    INC LR7 1 ; BLT.S LR7 {{ cr.group_count }} group ;;
{% endif %}
    ADD LR6 LR6 {{ cr.batch_stride }} ; INC LR5 1 ; BLT.S LR5 {{ cr.batch_limit }} batch ;;
    ADD LR4 LR4 {{ cr.plane_rows }} ; INC LR3 1 ; BLT.S LR3 {{ cr.channel_limit }} channel ;;
    HALT ;;
