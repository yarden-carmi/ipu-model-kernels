    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
    DEC LR3 1 ;;
batch_loop:
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel_loop:
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR6 CR0 ;;
    BEQ {{ cr.channel_rows }} CR0 last_row ;;
row_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channel_rows }} row_loop ;;
last_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    INC LR4 1 ; INC LR5 1 ;;
    INC.MODP2 LR5 CR0 7 ;;
    BNE LR5 CR0 no_next_chunk ;;
    INC LR2 1 ;;
no_next_chunk:
    BLT.S LR4 {{ cr.channels }} channel_loop ;;
    INC LR7 1 ; BLT.S LR7 {{ cr.batch }} batch_loop ;;
    HALT ;;
