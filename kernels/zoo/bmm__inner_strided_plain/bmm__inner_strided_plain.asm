    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 {{ cr.heads }}.H ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR7 CR0 ; DEC LR0 1 ;;
    SET LR8 LR15 ;;
    DEC LR8 1 ;;
group:
    SET LR10 CR0 ; SET LR4 LR1 ; SET LR13 {{ cr.heads }}.L ;;
head:
    SET LR12 {{ cr.sizes }}.H ;;
pair:
    SET LR9 CR0 ; SET LR11 CR0 ;;
column:
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR5 LR4 ; SET LR6 {{ cr.sizes }}.L ; SET LR3 LR10 ;;
    INC LR2 1 ;;
query:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR7 ;;
    MULT.RC.VV LR3 R0 0 LR7 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.L ; DEC LR6 1 ;;
    ADD LR3 LR3 {{ cr.k }} ; INC LR9 1 ; BNE LR9 LR8 no_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; SET LR9 CR0 ;;
no_full:
    BLT.S LR3 LR15 no_wrap ;;
    DEC LR3 128 ; INC LR5 1 ;;
no_wrap:
    BNE LR6 CR0 query ;;
    DEC LR12 1 ; INC LR11 1 ; BEQ LR11 CR1 pair_end ;;
    BNE LR12 CR0 column ;;
pair_end:
    BEQ LR9 CR0 pair_done ;;
    BEQ LR11 CR1 odd_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; B pair_done ;;
odd_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ;;
pair_done:
    BNE LR12 CR0 pair ;;
    SET LR4 LR5 ; SET LR10 LR3 ; DEC LR13 1 ; BNE LR13 CR1 head ;;
next_group:
    ADD LR1 LR1 {{ cr.group_rows }} ; DEC LR14 1 ; BNE LR14 CR1 group ;;
    HALT ;;
