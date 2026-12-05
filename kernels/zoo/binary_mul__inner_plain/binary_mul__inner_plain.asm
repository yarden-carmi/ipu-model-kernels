    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR2 LR2 CR1 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
