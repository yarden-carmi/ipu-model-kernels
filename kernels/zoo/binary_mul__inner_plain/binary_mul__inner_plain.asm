    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;; SET LR13 CR0 ;;
    INC LR11 128 ; INC LR12 128 ;; INC LR12 128 ;;
batch:
    SET LR2 CR0 ; SET LR7 LR1 ; SET LR8 CR0 ;;
column:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR7 ;; SET LR6 CR0 ;;
gather:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.c0 }} LR10 ;;
    MULT.RC.VE LR10 LR8 0 LR13 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.c2 }} LR11 ;;
    MULT.RC.VE LR11 LR8 0 LR13 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.c1 }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR13 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR4 1 ; ADD LR5 LR5 {{ cr.channel_stride }} ;;
    INC LR6 1 ; BLT.S LR4 LR15 channel_ok ;;
    SET LR4 CR0 ; INC LR3 1 ; ADD LR7 LR7 {{ cr.ic }} ;;
    SET LR5 LR7 ;;
channel_ok:
    BEQ LR3 {{ cr.height }} last_store ;;
    INC LR13 128 ;;
    BLT.S LR6 LR13 partial ;;
    SET LR13 CR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;; INC LR0 1 ; SET LR6 CR0 ;;
    B gather ;;
partial:
    SET LR13 CR0 ;; B gather ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;; INC LR0 1 ;;
    SUB LR7 LR7 {{ cr.channel_stride }} ; INC LR2 1 ; INC LR8 1 ;;
    INC LR13 128 ;;
    BNE LR8 LR13 no_wrap ;;
    SET LR8 CR0 ; INC LR7 1 ;;
no_wrap:
    SET LR13 CR0 ;;
    BLT.S LR2 LR14 column ;;
    SET LR4 CR0 ;;
advance_batch:
    ADD LR1 LR1 {{ cr.channel_stride }} ; INC LR4 1 ;; BLT.S LR4 LR15 advance_batch ;;
    DEC LR9 1 ;; BNE LR9 CR0 batch ;;
    HALT ;;
