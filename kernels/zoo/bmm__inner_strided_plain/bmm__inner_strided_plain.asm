{# Gather one key vector into a row, then form all query dot products. #}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR13 CR0 ;;
group:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
column:
    SET LR9 LR6 ; SET LR4 CR0 ; SET LR14 {{ cr.heads }}.L ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR8 LR15 head ;;
    INC LR9 1 ;;
head:
    SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR10 {{ cr.dims }}.L ;;
    BLT.S LR15 LR10 wide_keys ;;
    B narrow_keys ;;
narrow_keys:
    SET LR10 {{ cr.reduce }}.L ;;
narrow_loop:
    LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD2 1 ; ADDB LRD0 {{ cr.dims }}.L ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD2 1 ; ADDB LRD0 {{ cr.negn }} ; INC LR9 1 ;;
    DEC LR10 2 ;;
    BNE LR10 CR0 narrow_loop ;;
    B key_ready ;;
wide_keys:
    SET LR10 {{ cr.reduce }}.L ;;
wide_loop:
    LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD2 1 ; INC LR9 2 ; DEC LR10 1 ;;
    BNE LR10 CR0 wide_loop ;;
key_ready:
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR13 ;;
    LD.MULT.CYCLIC LR13 {{ cr.packed }} LR13 ; ADD LR11 LR5 LR4 ; SET LR12 {{ cr.dims }}.H ;;
    SET LR15 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
query:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.RC.VV LR13 R0 0 LR13 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR15 {{ cr.widths }}.L ; ADD LR11 LR11 {{ cr.heads }}.L ; DEC LR12 1 ;;
    INC LR15 1 ; BEQ LR12 CR0 last_query ;;
    BLT.S LR15 LR10 query ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.reduce }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; SET LR15 CR0 ; B query ;;
last_query:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR4 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 head ;;
    ADDBI LRD0 1 ; INC LR8 1 ; SET LR15 CR0 ;;
    INC LR15 128 ; BNE LR8 LR15 no_wrap ;;
    ADDBI LRD0 -128 ;;
no_wrap:
    BLT.S LR8 {{ cr.dims }}.L column ;;
    ADD LR5 LR5 {{ cr.lhsstride }} ; ADD LR6 LR6 {{ cr.heads }}.H ;;
    BLT.S LR5 {{ cr.lhsend }} group ;;
    HALT ;;
