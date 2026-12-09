{% macro copy(ds) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
{% if in0_d2 <= 128 and in0_d1 <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; DEC LR1 1 ;;
batch_fast:
    SET LR5 LR6 ; SET LR4 CR0 ;;
width_fast:
    SET LR2 LR5 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.chunks }} ;;
{% for c in range(in0_d1) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if not loop.last %}; ADD LR2 LR2 {{ cr.channel_stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% else %}; INC LR4 1 ; BLT.S LR4 {{ cr.width_limit }} width_fast {% endif %} ;;
{% endfor %}
    ADD LR6 LR6 {{ cr.batch_stride }} ; INC LR7 1 ; BLT.S LR7 {{ cr.batch_limit }} batch_fast ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; DEC LR1 1 ;;
batch:
    SET LR5 LR6 ; SET LR4 CR0 ;;
width:
    SET LR2 LR5 ; SET LR3 CR0 ;;
channel:
{% if in0_d2 // 128 > 0 %}
    SET LR8 CR0 ;;
full:
    {{ copy(cr.active) }}
    INC LR8 1 ; BLT.S LR8 {{ cr.full_limit }} full ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ copy(cr.width_tail) }}
{% endif %}
    ADD LR2 LR2 {{ cr.channel_skip }} ; INC LR3 1 ; BLT.S LR3 {{ cr.channel_limit }} channel ;;
    ADD LR5 LR5 {{ cr.chunks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.width_limit }} width ;;
    ADD LR6 LR6 {{ cr.batch_stride }} ; INC LR7 1 ; BLT.S LR7 {{ cr.batch_limit }} batch ;;
    HALT ;;
{% endif %}
