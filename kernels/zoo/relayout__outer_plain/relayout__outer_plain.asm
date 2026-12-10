{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR8 1 ;;
    BEQ {{ count }} CR0 {{ tag }}_done ;;
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR8 1 ; BLT.S LR8 {{ count }} {{ tag }} ;;
{{ tag }}_done:
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;; DEC LR1 1 ;;
batch:
    SET LR13 CR0 ; SET LR14 LR3 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR15 LR14 ;;
height:
    BEQ {{ cr.full_width_count }} CR0 width_tail ;;
    SET LR9 CR0 ;;
width_full:
    SET LR2 LR15 ;;
    SET LR12 CR0 ;; INC LR12 127 ;;
    {{ chunk('LR12', cr.active, 'full_rows') }}
    ADD LR15 LR15 {{ cr.full_width_step }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.full_width_count }} width_full ;;
width_tail:
    BEQ {{ cr.tail_count }} CR0 width_done ;;
    SET LR2 LR15 ;; {{ chunk(cr.tail_limit, cr.single_tail, 'tail_rows') }}
width_done:
    ADDBI LRD4 1 ; INC LR13 1 ;; INC LR10 1 ;;
    SET LR8 CR0 ;; INC LR8 128 ;; BLT.S LR10 LR8 no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR14 1 ;;
no_wrap:
    BLT.S LR13 {{ cr.channels_limit }} channel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches_limit }} batch ;;
    HALT ;;
