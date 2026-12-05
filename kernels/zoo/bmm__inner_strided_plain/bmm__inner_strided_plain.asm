    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ; SET LR3 CR0 ; SET LR2 CR1 ;;
    INC LR3 128 ; INC LR2 1 ;;
    MULT.EE LR15 CR0 0 LR15 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.packed }} LR2 ;;
    LD.MULT.CYCLIC LR2 {{ cr.packed }} LR3 ;;
group:
    SET LR8 {{ cr.offset }} ; SET LR9 CR0 ; SET LR10 {{ cr.heads }}.L ;;
normalize:
    BLT.S LR8 {{ cr.limit }}.L head ;;
    DEC LR8 128 ; INC LR9 1 ; B normalize ;;
head:
    SET LR11 {{ cr.rows }}.L ; SET LR12 LR6 ;;
row:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    MULT.EE LR15 CR0 0 LR15 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR14 128 ;;
    BNE LR8 CR0 anchor_first ;;
    ADDBI LRD2 127 ;;
anchor_first:
    MULT.RC.VE LR14 {{ cr.tiny }} 0 LR15 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 LR8 ;;
    ADDB LRD2 LR8 ;;
gather:
    MULT.EE LR13 CR1 0 LR15 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    INC LR13 1 ; INC LR14 1 ; ADDBI LRD2 1 ; BEQ LR13 {{ cr.heads }}.H gather_done ;;
    BLT.S LR14 {{ cr.limit }}.L gather ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.packed }} LR15 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    MULT.EE LR15 CR0 0 LR15 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR14 128 ; ADDBI LRD2 127 ;;
    MULT.RC.VE LR14 {{ cr.tiny }} 0 LR15 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ; B gather ;;
gather_done:
    ADD LR14 LR8 {{ cr.dims }}.L ;;
    BLT.S {{ cr.limit }}.L LR14 second_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.packed }} LR15 ; B compute ;;
second_store:
    SET LR0 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.packed }} LR0 ;;
compute:
    ADD LR13 LR5 LR9 ; SET LR0 CR0 ; SET LR1 {{ cr.dims }}.H ;;
    SET LR3 CR1 ; BNE LR8 CR0 dot ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
dot:
    LD.MULT R0 LR15 {{ cr.packed }} ;;
    LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR3 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.ds }}.H ;;
    BLT.S {{ cr.limit }}.L LR14 dot_second ;;
    B dot_next ;;
dot_second:
    SET LR2 CR1 ;;
    LD.MULT R0 LR2 {{ cr.packed }} ;;
    SET LR2 LR13 ;;
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR15 ;;
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
    MULT.RC.VV LR15 R0 0 LR2 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.ds }}.H ;;
dot_next:
    ADD LR13 LR13 {{ cr.steps }}.L ; INC LR0 1 ; DEC LR1 1 ;;
    BEQ LR1 CR0 dot_end ;;
    BLT.S LR0 {{ cr.limit }}.L dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR0 CR0 ;;
    INC LR7 1 ; B dot ;;
dot_end:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR12 LR12 {{ cr.heads }}.L ; DEC LR11 1 ;;
    INC LR7 1 ; BGT.S LR11 CR0 row ;;
    INC LR6 1 ; ADD LR8 LR8 {{ cr.dims }}.L ; DEC LR10 1 ; BGT.S LR10 CR1 normalize ;;
    ADD LR5 LR5 {{ cr.steps }}.H ; ADD LR6 LR6 {{ cr.rows }}.H ; BLT.S LR7 {{ cr.limit }}.H group ;;
    HALT ;;
