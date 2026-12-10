    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
width:
    SET LR9 CR0 ; SET LR10 LR1 ;;
chunk:
    {% macro half(h) %}
    {% for b in range(in0_d0) %}
    SET LR11 LR10 ;;
    {% if b %}ADD LR11 LR11 {{ cr.batch_step }} ;{% endif %}
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; SET LR7 {{ cr.dst_hi }} ;;
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ; SET LR6 {{ cr.dst_lo }} ;;
    {% if h %}ADDBI LRD4 64 ;;{% endif %}
    {% if b %}ADDBI LRD6 {{ b }} ;;{% endif %}
    {% for i in range(8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;
    {% if not loop.first %}ADDBI LRD4 8 ; ADDBI LRD6 {{ 8 * in0_d0 }} ;{% endif %} ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endmacro %}
    {{ half(0) }}
    {{ half(1) }}
    INC LR10 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.chunks }} chunk ;;
    ADD LR1 LR1 {{ cr.chunk_step }} ; INC LR3 1 ; BLT.S LR3 {{ cr.width }} width ;;
    HALT ;;
