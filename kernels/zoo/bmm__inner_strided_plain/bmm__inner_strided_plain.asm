{# Each key is a row; two query rows share the output accumulator. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; DEC LR0 1 ; DEC LR9 1 ;;
    INC LR15 128 ;;
group:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR12 {{ cr.heads }}.L ;;
head:
    SET LR6 LR2 ; SET LR11 {{ cr.heads }}.H ;;
query:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR14 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR15 ;;
row_start:
    SET LR8 LR4 ; SET LR7 {{ cr.n }} ;;
    DEC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 dot_last ;;
dot:
    MULT.RC.VV LR3 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.H ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR9 1 ; INC LR8 1 ; DEC LR7 1 ; BNE LR7 CR1 dot ;;
dot_last:
    MULT.RC.VV LR3 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.H ; INC LR9 1 ;;
    ADD LR3 LR3 {{ cr.k }} ; DEC LR11 1 ;;
    BLT.S LR3 LR15 query_advanced ;;
    DEC LR3 128 ; INC LR6 1 ;;
query_advanced:
    BEQ LR10 CR0 second ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    BNE LR11 CR0 query ;;
    B next_head ;;
second:
    SET LR10 CR1 ; BNE LR11 CR0 query ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; SET LR10 CR0 ;;
next_head:
    SET LR9 CR0 ; SET LR2 LR6 ; ADD LR4 LR4 {{ cr.bhead }} ;;
    DEC LR9 1 ; DEC LR12 1 ; BEQ LR12 CR1 next_group ;;
    B head ;;
next_group:
    ADD LR1 LR1 {{ cr.agroup }} ; DEC LR13 1 ; BNE LR13 CR1 group ;;
    HALT ;;
