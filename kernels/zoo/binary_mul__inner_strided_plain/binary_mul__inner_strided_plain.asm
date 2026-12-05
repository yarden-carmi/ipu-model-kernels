    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR1 1 ;;
group:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR5 LR0 ; SET LR3 CR1 ;;
    BEQ CR0 {{ cr.full_chunks }} last ;;
chunk:
    MULT.VE LR2 {{ cr.nx_scale }} 0 LR2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR1 1 ; INC LR5 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.full_chunks }} chunk ;;
last:
    MULT.VE LR2 {{ cr.nx_scale }} 0 LR2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR0 LR0 {{ cr.in_chunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.groups }} group ;;
    HALT ;;
