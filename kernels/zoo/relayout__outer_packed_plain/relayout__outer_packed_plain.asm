    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR11 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR12 LR2 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR13 CR0 ;;
    {% if in0_d1 % 128 %}INC LR7 {{ in0_d1 % 128 }} ;;{% endif %}
    {% if in0_d1 // 128 %}INC LR13 {{ in0_d1 // 128 }} ;;{% endif %}
channel:
    SET LR3 LR12 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    {% macro pair() %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR15 LR3 LR13 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; LD.MULT R0 LR15 {{ cr.in0 }} ;;
    ADDBI LRD8 1 ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR14 1 ;;
    {% endmacro %}
    {% if in0_d2 // 128 %}
chunk:
    SET LR14 CR0 ;;
pair_loop:
    {{ pair() }}
    ADDBI LRD8 1 ; BLT.S LR14 {{ cr.block_count }} pair_loop ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR4 1 ;; BLT.S LR4 {{ cr.full_width_count }} chunk ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    {% if (in0_d2 % 128) // 2 %}
    SET LR14 CR0 ;;
tail_loop:
    {{ pair() }}
    ADDBI LRD8 1 ; BLT.S LR14 {{ cr.tail_pairs }} tail_loop ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    INC LR10 1 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 {{ cr.full }} no_wrap0 ;;
    SET LR6 CR0 ; INC LR12 1 ; DEC LR13 1 ;;
no_wrap0:
    BLT.S LR7 {{ cr.full }} no_wrap1 ;;
    SET LR7 CR0 ; INC LR13 1 ;;
no_wrap1:
    BLT.S LR10 {{ cr.channels_limit }} channel ;;
    ADD LR2 LR2 {{ cr.out_skip }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches_limit }} batch ;;
    HALT ;;
