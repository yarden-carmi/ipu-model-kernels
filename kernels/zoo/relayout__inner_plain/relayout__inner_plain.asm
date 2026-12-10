{# Iterate output rows in [0,1,2] order, gathering input [1,0,2]. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR10 CR0 ;; DEC LR1 1 ;;
batch:
    SET LR4 LR3 ; SET LR11 CR0 ;;
channel:
    SET LR2 LR4 ; SET LR12 CR0 ;; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    {% if (in0_d2 + 127) // 128 <= 32 %}
    {% for i in range((in0_d2 + 127) // 128 - 1) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    {% endfor %}
    {% else %}
width:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.width_loop_end }} width ;;
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR4 LR4 {{ cr.batch_stride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.channels_limit }} channel ;;
    ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.batches_limit }} batch ;;
    HALT ;;
