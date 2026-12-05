    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    BEQ {{ cr.chunks }} CR1 fast_batch ;;
batch:
    SET LR3 CR0 ;;
head:
    SET LR5 CR0 ;;
pixel:
    SET LR6 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.attention_top }} 0 LR0 {{ cr.ds_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; BLT.S LR6 {{ cr.chunks }} full ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR5 1 ; BEQ CR0 CR0 next ;;
full:
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BEQ CR0 CR0 chunk ;;
next:
    BLT.S LR5 {{ cr.width }} pixel ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.heads }} head ;;
    ADD LR1 LR1 {{ cr.skip }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.batches }} batch ;;
    HALT ;;
fast_batch:
    SET LR3 CR0 ;;
fast_head:
    SET LR5 CR0 ;;
fast_pixel:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.attention_top }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR5 1 ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S LR5 {{ cr.width }} fast_pixel ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.heads }} fast_head ;;
    ADD LR1 LR1 {{ cr.skip }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.batches }} fast_batch ;;
    HALT ;;
