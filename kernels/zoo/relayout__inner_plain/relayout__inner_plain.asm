    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR4 LR1 ; SET LR5 CR0 ; SET LR2 LR7 ;; DEC LR2 1 ;;
channel:
{% if (in0_d2 + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% for i in range((in0_d2 + 127) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ (cr.tail if i == (in0_d2 + 127) // 128 - 1 else cr.active) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; {% if i != (in0_d2 + 127) // 128 - 1 %}LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; {% endif %}INC LR4 1 ; INC LR2 1 ;;
{% endfor %}
    ADD LR2 LR2 {{ cr.out_step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.channels }} channel ;;
    ADD LR1 LR1 {{ cr.batch_step }} ; ADD LR7 LR7 {{ cr.chunk_count }} ; INC LR3 1 ; BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
{% else %}
    SET LR6 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BLT.S LR6 {{ cr.chunks }} full_chunk ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR4 1 ; INC LR2 1 ;;
    ADD LR2 LR2 {{ cr.out_step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.channels }} channel ;;
    ADD LR1 LR1 {{ cr.batch_step }} ; ADD LR7 LR7 {{ cr.chunk_count }} ; INC LR3 1 ; BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
full_chunk:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR4 1 ; INC LR2 1 ; INC LR6 1 ; B chunk ;;
{% endif %}
