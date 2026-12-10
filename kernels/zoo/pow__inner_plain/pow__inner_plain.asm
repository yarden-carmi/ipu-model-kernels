    {# Square each lane in the input format and quantize in the output format. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.rows }} ;;
    SET LR3 {{ cr.chunks }} ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR3 1 ;;
    BEQ LR3 CR0 last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR2 1 ;;
    INC LR1 1 ; BNE LR2 CR0 loop ;;
    HALT ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR2 1 ; SET LR3 {{ cr.chunks }} ;;
    INC LR1 1 ; BNE LR2 CR0 loop ;;
    HALT ;;
