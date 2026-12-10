    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;; DEC LR2 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
batch:
    SET LR11 CR0 ;;
item:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR8 CR0 ;;
element:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ;;
    BLT.S LR9 {{ cr.full }} src_not_full ;;
    SET LR9 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;; INC LR1 1 ;;
    {% if in0_d2 > 128 %}
    BLT.S LR8 {{ cr.width_limit }} reload ;;
    BEQ CR0 CR0 src_not_full ;;
reload:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% endif %}
src_not_full:
    BLT.S LR10 {{ cr.full }} dst_not_full ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR10 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
dst_not_full:
    BLT.S LR8 {{ cr.width_limit }} element ;;
    {% if in0_d2 % 128 %}
    INC LR1 1 ;;
    {% endif %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR4 CR0 ;; SET LR5 CR0 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.channels_limit }} item ;;
    {% if (in0_d1 * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endif %}
    {% if ((in0_d1 + 255) // 256) * 2 * in0_d2 > (in0_d1 * in0_d2 + 127) // 128 %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR13 CR0 ;;
padding:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.out_skip }} padding ;;
    {% endif %}
    SET LR11 CR0 ; SET LR10 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.batches_limit }} batch ;;
    HALT ;;
