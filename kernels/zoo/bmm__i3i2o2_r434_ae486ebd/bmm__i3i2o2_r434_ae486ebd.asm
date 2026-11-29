    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR3 {{ cr.heads }}.L ; SET LR4 {{ cr.start_row }}.L ; SET LR5 LR13 ;;
head:
    SET LR6 {{ cr.n_wrap }}.L ; SET LR7 LR1 ;;
column:
    SET LR8 LR0 ; SET LR9 {{ cr.m }} ;;
    SET LR10 CR0 ; ADD LR11 LR7 LR4 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR10 ;;
    ADD LR12 LR5 {{ cr.k }} ;;
    BLE.S LR12 LR15 loaded ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR15 ;;
loaded:
    SET LR11 {{ cr.n_wrap }}.H ;;
tile:
    SET LR10 CR0 ; SET LR12 CR0 ; DEC LR15 1 ;;
row:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VV LR5 R0 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.ds }}.L ; INC LR8 16 ; DEC LR11 1 ; BGT.S LR11 CR1 no_wrap ;;
    SUB LR8 LR8 {{ cr.start_row }}.H ; SET LR11 {{ cr.n_wrap }}.H ;;
    INC LR8 1 ;;
no_wrap:
    INC LR10 1 ; BLT.S LR10 LR15 row_check ;;
    B full ;;
row_check:
    BLT.S LR10 LR9 row ;;
    INC LR15 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR7 LR7 {{ cr.bstride }} ; DEC LR6 1 ; BGT.S LR6 CR1 column ;;
    INC LR0 4 ; ADD LR5 LR5 {{ cr.k }} ;;
    BLT.S LR5 LR15 no_carry ;;
    DEC LR5 128 ; INC LR4 1 ;;
no_carry:
    DEC LR3 1 ; BGT.S LR3 CR1 head ;;
    ADD LR0 LR0 {{ cr.a_gap }} ; ADD LR1 LR1 {{ cr.b_group }} ; DEC LR14 1 ; BGT.S LR14 CR1 group ;;
    HALT ;;
full:
    INC LR15 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.heads }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    DEC LR9 128 ; BGT.S LR9 LR15 tile ;;
    ADD LR7 LR7 {{ cr.bstride }} ; DEC LR6 1 ; BGT.S LR6 CR1 column ;;
    INC LR0 4 ; ADD LR5 LR5 {{ cr.k }} ;;
    BLT.S LR5 LR15 no_carry ;;
    DEC LR5 128 ; INC LR4 1 ; B no_carry ;;
