{# Traverse output in N,H,C order, gathering whole width rows from N,C,H. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR14 CR0 ; DEC LR2 1 ;;
batch:
    SET LR13 LR15 ; SET LR12 CR0 ;;
height:
    SET LR3 LR13 ; SET LR11 CR0 ;;
    DEC LR3 1 ;;
channel:
{% macro row(mask) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% if 128 < in0_d3 <= 256 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width_tail_new }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
{% if (in0_d3 - 1) // 128 <= 32 %}
{% for chunk in range((in0_d3 - 1) // 128) %}
    {{ row(cr.active) }}
{% endfor %}
{% else %}
    SET LR10 CR0 ;;
width_loop:
    {{ row(cr.active) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.full_width_rows }} width_loop ;;
{% endif %}
    {{ row(cr.width_tail_new) }}
{% endif %}
    ADD LR3 LR3 {{ cr.channel_skip }} ; INC LR11 1 ;;
    {% if in0_d1 > 1 %}BLT.S LR11 {{ cr.channels }} channel ;;{% endif %}
    ADD LR13 LR13 {{ cr.width_rows }} ; INC LR12 1 ;;
    {% if in0_d2 > 1 %}BLT.S LR12 {{ cr.height }} height ;;{% endif %}
    ADD LR15 LR15 {{ cr.batch_stride_new }} ; INC LR14 1 ;;
    {% if in0_d0 > 1 %}BLT.S LR14 {{ cr.batches_new }} batch ;;{% endif %}
    HALT ;;
