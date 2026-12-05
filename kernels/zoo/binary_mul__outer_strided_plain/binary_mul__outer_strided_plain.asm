    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 LR2 ; SET LR14 CR0 ;;
sequence:
    SET LR5 LR4 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR12 {{ cr.first_row_end }} ;;
new_row:
    SET LR10 CR0 ; SET LR11 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR3 CR0 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
feature:
    # LR12 is the last feature index in this output row. BEQ sees LR6 before INC.
    MULT.EE LR3 {{ cr.coefficient }} 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADD LR5 LR5 {{ cr.blocks }} ; INC LR6 1 ; BEQ LR6 LR12 finish_row ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADDBI LRD10 1 ; BEQ CR0 CR0 feature ;;
finish_row:
    BEQ LR6 {{ cr.feature_count }} last_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR12 {{ cr.feature_count }} ;;
    DEC LR12 1 ;;
    BEQ CR0 CR0 new_row ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    INC LR3 1 ; INC LR14 1 ;;
    BGE.S LR14 {{ cr.in0_d1 }} next_batch ;;
    BLT.S LR3 {{ cr.row_width }} sequence ;;
    SET LR3 CR0 ; INC LR4 1 ;;
    BEQ CR0 CR0 sequence ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_stride }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.in0_d0 }} batch ;;
    HALT ;;
