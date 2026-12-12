    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 127 ;;
batch_loop:
    SET LR6 CR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
width_loop:
    SET LR9 CR0 ; SET LR10 LR7 ;;
channel_loop:
    SET LR11 LR10 ; SET LR12 CR0 ;;
chunk_loop:
    SET LR13 CR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
gather:
    MULT.EE LR1 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.one }}.L ; ADD LR11 LR11 {{ cr.stride }} ; INC LR12 1 ;;
    BEQ LR12 {{ cr.height }} last_chunk ;;
    INC LR13 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; BLT.S LR13 LR14 gather ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B chunk_loop ;;
last_chunk:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR10 LR10 {{ cr.plane }} ; INC LR9 1 ;;
    INC LR2 1 ;;
    BLT.S LR9 {{ cr.counts }}.L channel_loop ;;
    INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR14 LR1 wrap ;;
    B no_wrap ;;
wrap:
    SET LR1 CR0 ; INC LR7 1 ;;
no_wrap:
    BLT.S LR6 {{ cr.width }} width_loop ;;
    ADD LR3 LR3 {{ cr.batch }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.counts }}.H batch_loop ;;
    HALT ;;
