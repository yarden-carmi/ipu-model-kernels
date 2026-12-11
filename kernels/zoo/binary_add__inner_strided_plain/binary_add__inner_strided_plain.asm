    SET LR5 CR0 ; SET LR6 CR0 ; SET LR4 CR0 ;;
    INC LR11 1 ; DEC LR4 1 ;;
channel:
    SET LR10 CR0 ;;
replica:
    SET LR1 LR6 ; SET LR9 CR0 ; LD.MULT R0 LR6 {{ cr.in2 }} ;;
copy_row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 2 ; INC LR9 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR9 {{ cr.copy_limit }} copy_row ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.row_tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR10 1 ; BLT.S LR10 LR11 replica ;;
    INC LR5 1 ; INC LR6 1 ; BLT.S LR5 {{ cr.channels }} channel ;;
    HALT ;;
