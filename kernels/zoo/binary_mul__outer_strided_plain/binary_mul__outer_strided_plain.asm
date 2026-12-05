    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
head_loop:
    SET LR9 CR0 ; SET LR13 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
pair_loop:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    ADD LR3 LR2 LR13 ;;
channel_loop:
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    ADDB LRD6 LR8 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 1 ; ADDB LRD6 {{ cr.width }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 -1 ; ADD LR3 LR3 LR12 ; INC LR8 1 ; BLT.S LR8 {{ cr.width }}.H channel_loop ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_hi_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.fp_lo_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.nx_lo }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR9 1 ; ADDBI LRD4 2 ;;
    BGE.S LR9 {{ cr.pairs }} next_head ;;
    BGE.S LR4 CR0 pair_loop ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR13 1 ; B pair_loop ;;
next_head:
    SUB LR2 LR3 LR13 ; INC LR10 1 ; DEC LR11 1 ;;
    BLT.S LR10 LR14 more_heads ;;
    ADD LR2 LR2 LR15 ; SET LR10 CR0 ;;
more_heads:
    BGT.S LR11 CR0 head_loop ;;
    HALT ;;
