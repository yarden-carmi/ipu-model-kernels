    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
channel:
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    BEQ {{ cr.chunks }} CR1 fast_loop ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR8 1 ;;
    BEQ LR8 {{ cr.chunks }} last_chunk ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B next_row ;;
last_chunk:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR8 CR0 ;;
next_row:
    INC LR1 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.spatial_rows }} row ;;
    B channel_done ;;
fast_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    SET LR9 LR1 ; SET LR10 LR1 ;;
    DEC LR10 1 ; BEQ LR7 {{ cr.row_limit }} fast_last ;;
fast_pipeline:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR10 1 ; INC LR9 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.pipeline_limit }} fast_pipeline ;;
fast_last:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR1 LR9 ;;
    INC LR1 1 ;;
channel_done:
    INC.MODP2 LR4 CR1 7 ; INC LR6 1 ;;
    BNZ LR4 no_wrap ;;
    INC LR5 1 ;;
no_wrap:
    BLT.S LR6 {{ cr.channels }} channel ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
