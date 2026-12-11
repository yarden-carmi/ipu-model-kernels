{% macro row(mask, counter='', limit='', label='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% if counter %}; INC {{ counter }} 1 ; BLT.S {{ counter }} {{ limit }} {{ label }}{% endif %} ;;
{% endmacro %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 CR0 ; SET LR7 LR3 ; SET LR8 LR4 ;;
batch:
    SET LR1 LR7 ; SET LR2 LR8 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d3 <= 128 or in0_d3 % 128 == 0 %}
    SET LR9 CR0 ;;
rows:
    {{ row(cr.width_tail if in0_d3 <= 128 else cr.full, 'LR9', cr.plane_limit, 'rows') }}
{% else %}
    SET LR9 CR0 ;;
height:
    SET LR10 CR0 ;;
width:
    {{ row(cr.full, 'LR10', cr.width_blocks, 'width') }}
    {{ row(cr.width_tail) }}
    INC LR9 1 ; BLT.S LR9 {{ in0_d2 - 1 }} height ;;
{% endif %}
    ADD LR7 LR7 {{ cr.plane_size }} ; ADD LR8 LR8 {{ cr.output_batch_step }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batch_limit }} batch ;;
    ADD LR3 LR3 {{ cr.input_channel_step }} ; ADD LR4 LR4 {{ cr.plane_size }} ; INC LR5 1 ; BLT.S LR5 {{ cr.channel_limit }} channel ;;
    HALT ;;
