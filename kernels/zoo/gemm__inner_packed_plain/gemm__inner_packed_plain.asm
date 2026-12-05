    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 {{ cr.channels }} ;;
channel:
    SET LR7 {{ cr.planes }} ; SET LR9 CR0 ;;
plane:
    SET LR2 LR9 ; SET LR3 LR6 ; SET LR4 {{ cr.depth }} ;;
    LD.MULT R0 LR3 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; DEC LR4 1 ;;
    BEQ LR4 CR0 final_dot ;;
dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.planes }} ; INC LR3 1 ; DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; BNE LR4 CR0 dot ;;
final_dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ LR7 CR1 last_plane ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B stored ;;
last_plane:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
stored:
    INC LR5 1 ; INC LR9 1 ; DEC LR7 1 ; BNE LR7 CR1 plane ;;
    ADD LR6 LR6 {{ cr.wstride }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    HALT ;;
