    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
width:
    {% if in0_d1 == 224 %}
    SET LR3 LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    {% macro item() %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADDBI LRD6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% endmacro %}
    {% macro first() %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% endmacro %}
    {{ first() }}
channel_block:
    {% for i in range(8) %}{{ item() }}{% endfor %}
    INC LR8 1 ;; BLT.S LR8 {{ cr.block_count }} channel_block ;;
    {% for i in range(7) %}{{ item() }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {{ first() }}
channel_tail:
    {% for i in range(8) %}{{ item() }}{% endfor %}
    INC LR8 1 ;; BLT.S LR8 {{ cr.tail_count }} channel_tail ;;
    {% for i in range(7) %}{{ item() }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% else %}
    SET LR3 LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
channel:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR8 1 ; INC LR9 1 ;;
    ADDBI LRD6 1 ; BLT.S LR9 {{ cr.full }} no_full_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
no_full_store:
    BLT.S LR8 {{ cr.channels_limit }} channel ;;
    {% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% endif %}
    ADDBI LRD4 1 ; INC LR10 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.full }} no_chunk ;;
    SET LR11 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR2 1 ;;
no_chunk:
    BLT.S LR10 {{ cr.width_limit }} width ;;
    ADD LR2 LR2 {{ cr.batch_skip }} ; INC LR12 1 ;; BLT.S LR12 {{ cr.batches_limit }} batch ;;
    HALT ;;
