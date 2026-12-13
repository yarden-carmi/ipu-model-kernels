    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR7 LR1 ; SET LR8 CR0 ;;
column:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR7 ;; SET LR6 CR0 ;;
gather:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR8 {{ cr.scale }} 0 LR13 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.channel_stride }} ; INC LR4 1 ;;
    INC LR6 1 ; BLT.S LR4 {{ cr.in0_d1 }} channel_ok ;;
    SET LR4 CR0 ; INC LR3 1 ; ADD LR7 LR7 {{ cr.ic }} ;;
    SET LR5 LR7 ;;
channel_ok:
    INC LR13 128 ; BEQ LR3 {{ cr.in0_d2 }} last_store ;;
    BLT.S LR6 LR13 partial ;;
    SET LR13 CR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; SET LR6 CR0 ;;
    INC LR0 1 ;;
    B gather ;;
partial:
    SET LR13 CR0 ; B gather ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    SUB LR7 LR7 {{ cr.channel_stride }} ; INC LR2 1 ; INC LR8 1 ;;
    BNE LR8 LR13 no_wrap ;;
    SET LR8 CR0 ; INC LR7 1 ;;
no_wrap:
    SET LR13 CR0 ; BLT.S LR2 {{ cr.in0_d3 }} column ;;
    ADD LR1 LR1 {{ cr.batch_stride }} ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
