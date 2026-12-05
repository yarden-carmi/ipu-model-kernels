    INC LR10 124 ; SET LR14 {{ cr.width }} ;;
chunk:
    SET LR0 CR0 ; SET LR1 {{ cr.pattern }} ; SET LR2 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR3 {{ cr.pattern }} ; ADDB LRD0 LR4 ; SET LR15 CR0 ;;
    SET LR9 {{ cr.fullgroups }} ; BGT.S LR14 CR1 gather ;;
    SET LR9 {{ cr.tailgroups }} ;;
gather:
    MULT.VE LR12 CR1 0 LR12 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR4 4 ; INC LR15 1 ; BEQ LR4 LR10 wrap ;;
    ADDBI LRD0 4 ; ADDBI LRD2 4 ; BLT.S LR15 LR9 gather ;;
check:
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR12 CR1 0 LR12 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BEQ LR14 CR1 tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; DEC LR14 1 ; B next_chunk ;;
tail_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    SET LR14 {{ cr.width }} ; INC LR11 1 ; BLT.S LR11 {{ cr.last_row }} next_chunk ;;
    HALT ;;
next_chunk:
    INC LR7 1 ; B chunk ;;
wrap:
    BNE LR7 {{ cr.last_output }} wrap_load ;;
    BEQ LR15 LR9 check ;;
wrap_load:
    SET LR4 CR0 ; SET LR1 {{ cr.pattern }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    ADDBI LRD2 4 ; BEQ LR15 LR9 check ;;
    B gather ;;
