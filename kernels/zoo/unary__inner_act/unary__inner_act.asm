{% macro row(mask, loop=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% if loop %}; INC LR9 1 ; BLT.S LR9 {{ cr.width_blocks }} blocks{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d0 == 1 and (in0_d3 <= 128 or in0_d3 % 128 == 0) %}
    SET LR3 CR0 ;;
rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ (cr.width_tail if in0_d3 <= 128 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.total_last }} rows ;;
{% else %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 CR0 ; SET LR7 LR5 ;;
batch:
    SET LR2 LR7 ; DEC LR2 1 ; SET LR8 CR0 ;;
height:
{% if in0_d3 // 128 > 0 %}
    SET LR9 CR0 ;;
blocks:
    {{ row(cr.full, true) }}
{% endif %}
{% if in0_d3 % 128 %}
    {{ row(cr.width_tail) }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.height_limit }} height ;;
    ADD LR7 LR7 {{ cr.output_batch_step }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batch_limit }} batch ;;
    ADD LR5 LR5 {{ cr.plane_stride }} ; INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
{% endif %}
    HALT ;;
