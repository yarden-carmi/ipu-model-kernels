    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
group:
    SET LR4 {{ cr.rows_heads }}.H ;;
head:
    SET LR5 {{ cr.rows_heads }}.L ; SET LR6 CR0 ; SET LR7 LR0 ;;
row:
    SET LR8 CR0 ; SET LR15 {{ cr.bstride }} ;;
tile:
    SET LR9 LR7 ; ADD LR10 LR1 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR12 ;;
    MULT.RC.VE LR12 LR6 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.astride }} ; ADD LR10 LR10 {{ cr.bstride }} ; DEC LR11 1 ;;
    BLE.S LR11 CR0 finish ;;
loop:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR12 ;;
    MULT.RC.VE LR12 LR6 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.astride }} ; ADD LR10 LR10 {{ cr.bstride }} ; DEC LR11 1 ; BGT.S LR11 CR1 loop ;;
finish:
    BGT.S LR15 CR1 full ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
full:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; INC LR8 1 ; DEC LR15 1 ; BGT.S LR15 CR1 tile ;;
    INC.MODP2 LR6 CR1 7 ; DEC LR5 1 ;;
    BNE LR6 CR0 samechunk ;;
    INC LR7 1 ;;
samechunk:
    BGT.S LR5 CR0 row ;;
    ADD LR0 LR0 {{ cr.ahead }} ; ADD LR1 LR1 {{ cr.bhead }} ; DEC LR4 1 ; BGT.S LR4 CR1 head ;;
    ADD LR0 LR0 {{ cr.agap }} ; ADD LR1 LR1 {{ cr.bgap }} ; DEC LR3 1 ; BGT.S LR3 CR1 group ;;
    HALT ;;
