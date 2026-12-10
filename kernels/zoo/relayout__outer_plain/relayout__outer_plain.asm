    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR14 CR0 ;;
batch:
    SET LR12 LR2 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR13 LR12 ; SET LR10 CR0 ;;
width:
    SET LR3 LR13 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if in0_d2 <= 128 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% if in0_d2 > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% macro move_next() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ; ADDBI LRD6 1 ;;
    {% endmacro %}
    {% if (in0_d2 - 2) // 8 > 0 %}
height_fast:
    {% for i in range(8) %}{{ move_next() }}{% endfor %}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.height_limit }} height_fast ;;
    {% endif %}
    {% for i in range((in0_d2 - 2) % 8) %}{{ move_next() }}{% endfor %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if in0_d2 > 1 %}; ADDBI LRD6 1{% endif %} ;;
    NOP ;;
    {% else %}
height:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR8 1 ; INC LR9 1 ;;
    ADDBI LRD6 1 ;;
    {% if in0_d2 > 128 %}
    BLT.S LR9 {{ cr.full }} no_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR9 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
no_store:
    {% endif %}
    BLT.S LR8 {{ cr.height_limit }} height ;;
    {% endif %}
    {% if in0_d2 <= 128 or in0_d2 % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    ADD LR13 LR13 {{ cr.channel_chunks }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.width }} width ;;
    ADDBI LRD4 1 ; INC LR11 1 ; INC LR15 1 ;;
    {% if in0_d1 > 128 %}
    BLT.S LR15 {{ cr.full }} no_channel_chunk ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR12 1 ;;
no_channel_chunk:
    {% endif %}
    BLT.S LR11 {{ cr.channels }} channel ;;
    ADD LR2 LR2 {{ cr.batch_stride }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.batches }} batch ;;
    HALT ;;
