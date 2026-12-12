{# Gather each channel into the packed output row, accumulating both inputs. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR12 CR0 ;;
    INC LR12 127 ;;
batch_loop:
    SET LR11 CR0 ;;
row_loop:
    SET LR5 CR0 ; SET LR1 CR0 ; SET LR7 LR3 ;;
group_loop:
    SET LR9 CR0 ;;
    SET LR8 CR0 ; DEC LR9 1 ;;
slot_loop:
    SET LR6 CR0 ; SET LR10 LR7 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
channel_loop:
    MULT.EE LR1 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR9 1 ;;
    MULT.EE LR1 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; ADD LR10 LR10 {{ cr.plane }} ; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR6 1 ; BLT.S LR6 {{ cr.counts }}.L channel_loop ;;
    INC LR5 1 ; INC LR1 1 ; INC LR8 1 ;;
    BLT.S LR12 LR1 wrap ;;
    B no_wrap ;;
wrap:
    SET LR1 CR0 ; INC LR7 1 ;;
no_wrap:
    BEQ LR5 {{ cr.width }} last_group ;;
    BLT.S LR8 LR15 slot_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B group_loop ;;
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR3 {{ cr.stride }} ; INC LR11 1 ;;
    INC LR2 1 ;;
    BLT.S LR11 {{ cr.height }} row_loop ;;
    ADD LR3 LR3 {{ cr.batch }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.counts }}.H batch_loop ;;
    HALT ;;
