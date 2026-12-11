{# Input rows are width-major; output rows are height-major. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR2 1 ;;
batch:
    SET LR13 CR0 ; SET LR14 LR12 ;;
height:
    SET LR9 CR0 ; SET LR10 LR14 ;;
width:
{% if in0_d1 <= 128 %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.output_channel_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR3 LR10 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; B loaded ;;
channel:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
loaded:
    INC LR8 1 ; BLT.S LR8 {{ cr.channel_last_new }} full ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.output_channel_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B next_width ;;
full:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; B channel ;;
next_width:
{% endif %}
    ADD LR10 LR10 {{ cr.transpose_step }} ; INC LR9 1 ; BLT.S LR9 {{ cr.width_count_new }} width ;;
    ADD LR14 LR14 {{ cr.channel_chunks_new }} ; INC LR13 1 ; BLT.S LR13 {{ cr.height_count_new }} height ;;
    ADD LR12 LR12 {{ cr.input_batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batch_count_actual }} batch ;;
    HALT ;;
