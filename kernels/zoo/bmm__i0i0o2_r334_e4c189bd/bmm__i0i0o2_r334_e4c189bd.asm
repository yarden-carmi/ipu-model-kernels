    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ;;
group:
    SET LR3 {{ cr.heads }} ;;
head:
    SET LR14 LR2 ;;
    SET LR4 {{ cr.n }} ; SET LR5 CR0 ; SET LR6 CR0 ;;
column:
    SET LR7 CR0 ; SET LR13 {{ cr.chunks }}.L ;;
chunk:
    ADD LR8 LR0 LR7 ; ADD LR9 LR1 LR5 ; SET LR10 {{ cr.k }} ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ;;
    MULT.RC.VE LR11 LR6 0 LR11 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.chunks }}.L ; ADD LR9 LR9 {{ cr.chunks }}.H ; DEC LR10 1 ; BLE.S LR10 CR1 finish ;;
loop:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ;;
    MULT.RC.VE LR11 LR6 0 LR11 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.chunks }}.L ; ADD LR9 LR9 {{ cr.chunks }}.H ; DEC LR10 1 ; BGT.S LR10 CR1 loop ;;
finish:
    BLE.S LR13 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; INC LR7 1 ; DEC LR13 1 ; BGT.S LR13 CR1 chunk ;;
    ADD LR2 LR2 {{ cr.outstride }} ;;
    INC.MODP2 LR6 CR1 7 ; DEC LR4 1 ; BLE.S LR4 CR1 next_head ;;
    BNE LR6 CR0 column ;;
    INC LR5 1 ; B column ;;
next_head:
    ADD LR2 LR14 {{ cr.chunks }}.L ;;
    ADD LR0 LR0 {{ cr.ahead }} ; ADD LR1 LR1 {{ cr.bhead }} ; DEC LR3 1 ; BGT.S LR3 CR1 head ;;
    DEC LR12 1 ; BGT.S LR12 CR1 group ;;
    HALT ;;
