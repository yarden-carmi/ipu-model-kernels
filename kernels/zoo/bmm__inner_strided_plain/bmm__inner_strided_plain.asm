    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    SET LR10 CR0 ; INC LR11 126 ;;
    INC LR10 64 ;;
panel_group:
    SET LR5 {{ cr.heads }}.L ;;
panel_head:
    SET LR6 LR13 ;;
panel_tile:
    SET LR7 CR0 ;;
panel_k:
    SET LR8 LR1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
gather:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR4 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds1 }}.L ; INC LR8 1 ; INC LR9 1 ; BLT.S LR9 LR11 gather ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR2 ;;
    LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR4 ;;
    MULT.RC.VE LR4 CR1 0 LR4 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR2 ;;
    INC LR2 1 ; ADD LR1 LR1 {{ cr.cols }} ; INC LR7 1 ;;
    BLT.S LR7 LR10 panel_k ;;
    SUB LR1 LR1 {{ cr.head_b }} ; DEC LR6 1 ;;
    ADD LR1 LR1 LR12 ; BGT.S LR6 CR0 panel_tile ;;
    SUB LR1 LR1 {{ cr.cols }} ; DEC LR5 1 ;;
    ADD LR1 LR1 {{ cr.head_b }} ; BGT.S LR5 CR0 panel_head ;;
    SET LR1 CR0 ; INC LR3 1 ; DEC LR15 1 ; BGT.S LR15 CR1 panel_group ;;

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 {{ cr.heads }}.H ;;
compute_head:
    SET LR6 LR14 ;;
compute_row:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR7 LR13 ; SET LR8 LR1 ;;
compute_tile:
    SET LR9 LR3 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR4 ;;
    MULT.RC.VE LR4 LR9 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR4 ;;
    MULT.RC.VE LR4 LR9 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
    INC LR10 63 ;;
mac:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR4 ; INC LR9 1 ;;
    MULT.RC.VE LR4 LR9 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR4 ;;
    MULT.RC.VE LR4 LR9 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; DEC LR10 1 ; BGT.S LR10 CR1 mac ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; DEC LR7 1 ; BGT.S LR7 CR1 compute_tile ;;
    ADD LR0 LR0 {{ cr.astride }} ; DEC LR6 1 ; BGT.S LR6 CR1 compute_row ;;
    SUB LR0 LR0 {{ cr.agroup }}.L ; SET LR1 LR8 ; INC LR3 64 ;;
    BLT.S LR3 LR12 next_head ;;
    SET LR3 CR0 ; INC LR0 1 ;;
next_head:
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.heads }}.L next_group_check ;;
    SET LR5 CR0 ; ADD LR0 LR0 {{ cr.agroup }}.H ;;
next_group_check:
    DEC LR15 1 ; BGT.S LR15 CR1 compute_head ;;
    HALT ;;
