    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
group:
    SET LR4 LR12 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
head:
    SET LR7 LR14 ; SET LR8 LR1 ;;
column:
    LD.MULT R0 LR8 {{ cr.in1 }} ; SET LR9 CR0 ;;
chunk:
    ADD LR10 LR0 LR9 ; SET LR11 LR5 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR3 ;;
    ADD LR10 LR10 {{ cr.chunks }}.L ;;
    MULT.RC.VE LR3 LR11 0 LR3 {{ cr.dsizes }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR3 ;;
    ADD LR10 LR10 {{ cr.chunks }}.L ; INC LR11 1 ;;
    SET LR15 CR1 ;;
dot:
    MULT.RC.VE LR3 LR11 0 LR3 {{ cr.dsizes }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR3 ;;
    ADD LR10 LR10 {{ cr.chunks }}.L ; INC LR11 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.lastk }} dot ;;
    MULT.RC.VE LR3 LR11 0 LR3 {{ cr.dsizes }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR9 1 ; BLT.S LR9 {{ cr.chunks }}.H full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsizes }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    ADD LR8 LR8 {{ cr.bstride }} ; DEC LR7 1 ; BGT.S LR7 CR1 column ;;
    ADD LR0 LR0 {{ cr.ahead }} ; INC LR5 64 ; DEC LR4 1 ;;
    BLT.S LR5 LR6 no_wrap ;;
    SET LR5 CR0 ; INC LR1 1 ;;
no_wrap:
    BGT.S LR4 CR0 head ;;
    ADD LR0 LR0 {{ cr.agap }} ; ADD LR1 LR1 {{ cr.bgap }} ; DEC LR13 1 ; BGT.S LR13 CR1 group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsizes }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B chunk ;;
