{# The lane dimension is unchanged: transpose only the outer row indices. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
batch:
    SET LR8 LR11 ; SET LR14 CR0 ;;
channel:
    SET LR3 LR8 ; SET LR9 CR0 ;;
{% if (in0_d2 + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% for chunk in range((in0_d2 + 127) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% if not loop.last %} ; INC LR3 1{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.spatial_tail }}{% else %}{{ cr.active }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% if not loop.last %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% else %} ; ADD LR8 LR8 {{ cr.row_stride }} ; INC LR14 1 ; BLT.S LR14 {{ cr.channels_limit }} channel{% endif %} ;;
{% endfor %}
{% else %}
{% if in0_d2 > 128 %}
chunk:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.chunks_limit }} chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spatial_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR8 LR8 {{ cr.row_stride }} ; INC LR14 1 ; BLT.S LR14 {{ cr.channels_limit }} channel ;;
{% endif %}
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batches_limit }} batch ;;
    HALT ;;
