    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ;;
plane:
    SET LR3 CR0 ; SET LR4 CR0 ;;
pair:
    SET LR6 LR1 ; SET LR7 CR0 ; SET LR10 {{ cr.dst_lo }} ;;
    SET LR11 {{ cr.dst_hi }} ; SET LR12 {{ cr.src_lo }} ; SET LR13 {{ cr.src_hi }} ;;
    ADDB LRD12 LR4 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; BEQ {{ cr.groups_prev }} CR0 last_gather ;;
gather:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD10 0 ; INC LR6 1 ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    ADDBI LRD10 4 ; BLT.S LR7 {{ cr.groups_prev }} gather ;;
last_gather:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD10 0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR3 1 ; INC LR4 2 ;;
    INC LR2 1 ; BLT.S LR3 {{ cr.pairs }} pair ;;
    ADD LR1 LR1 {{ cr.groups }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.planes }} plane ;;
    HALT ;;
