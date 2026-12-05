    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BLT.S {{ cr.limit }} LR0 last ;;
loop:
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.limit }} loop ;;
last:
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
