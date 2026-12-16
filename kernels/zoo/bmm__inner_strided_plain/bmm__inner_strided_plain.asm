{# The heads views are contiguous in logical storage, not interleaved heads.
   Stage the current 64-feature query half at the start of a row, then
   reduce each contiguous key half into its output lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 64 ; INC LR13 128 ; SET LR14 {{ cr.s0_b }} ;;
    DEC LR7 1 ; SET LR11 LR13 ; SET LR15 CR1 ;;
    DEC LR11 1 ;;
head:
    SET LR8 {{ cr.s0_m }} ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR13 ;;
    MULT.RC.VE LR2 {{ cr.up }} 0 LR0 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    SET LR5 LR3 ; SET LR6 LR4 ;;
    SET LR9 {{ cr.s0_n }} ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
element:
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; DEC LR9 1 ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.ds }}.L ; INC LR10 1 ;;
    ADD LR6 LR6 LR12 ; BLT.S LR6 LR12 no_key_wrap ;;
    SET LR6 CR0 ; INC LR5 1 ;;
no_key_wrap:
    BEQ LR10 LR11 full_store ;;
    BNE LR9 CR0 element ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.down }} 0 LR0 {{ cr.ds }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B next_row ;;
full_store:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.down }} 0 LR0 {{ cr.ds }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR10 CR0 ;;
    DEC LR10 1 ; BNE LR9 CR0 element ;;
next_row:
    ADD LR2 LR2 LR12 ; DEC LR8 1 ;;
    BLT.S LR2 LR13 no_query_wrap ;;
    SET LR2 CR0 ; INC LR1 1 ;;
no_query_wrap:
    BNE LR8 CR0 row ;;
    SET LR3 LR5 ; SET LR4 LR6 ; DEC LR14 1 ;;
    BNE LR14 CR0 head ;;
    HALT ;;
