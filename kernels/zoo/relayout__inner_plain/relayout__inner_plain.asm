    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ; DEC LR1 1 ;;
plane:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR15 CR0 ;;
xloop:
    SET LR6 CR0 ; SET LR7 LR14 ;;
channel:
    ADD LR2 LR7 LR3 ; SET LR8 CR0 ;;
yblock:
    SET LR9 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
yloop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR2 LR2 {{ cr.ichunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    BEQ LR8 {{ cr.ys }} final_store ;;
    BEQ LR9 {{ cr.limit128 }} full_store ;;
    INC LR8 1 ; INC LR9 1 ; ADDBI LRD12 1 ; BEQ CR0 CR0 yloop ;;
full_store:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR8 1 ; BEQ CR0 CR0 yblock ;;
final_store:
    ACTIVATE.QUANTIZE identity {{ cr.ytail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR7 LR7 {{ cr.channelstride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.channels }} channel ;;
    BEQ LR4 {{ cr.xs }} plane_end ;;
    BEQ LR15 {{ cr.limit128 }} next_chunk ;;
    INC LR4 1 ; INC LR15 1 ; ADDBI LRD10 1 ; BEQ CR0 CR0 xloop ;;
next_chunk:
    INC LR4 1 ; INC LR3 1 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR15 CR0 ; BEQ CR0 CR0 xloop ;;
plane_end:
    SET LR14 LR7 ; INC LR5 1 ; BLT.S LR5 {{ cr.planes }} plane ;;
    HALT ;;
