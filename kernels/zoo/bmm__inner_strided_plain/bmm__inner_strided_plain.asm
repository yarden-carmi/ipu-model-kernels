{# Iterate heads, query rows, output tiles and reduction chunks in place. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ; SET LR4 {{ cr.mh }}.H ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR14 CR0 ;;
head:
    SET LR5 {{ cr.mh }}.L ; SET LR2 LR0 ;;
row:
    SET LR6 LR1 ; SET LR7 {{ cr.n }} ;;
tile:
    SET LR8 LR2 ; SET LR9 LR6 ; SET LR10 {{ cr.k_config }}.L ;;
    SET LR11 LR3 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR11 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
    INC LR11 1 ;;
    BLT.S LR11 LR15 chunk ;;
    SET LR11 CR0 ; INC LR8 1 ;;
chunk:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR12 LR15 ;;
    SUB LR12 LR12 LR11 ;;
    BLE.S LR12 LR10 chunk_ready ;;
    SET LR12 LR10 ;;
chunk_ready:
    SUB LR10 LR10 LR12 ; DEC LR11 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    DEC LR12 1 ; BEQ LR12 CR1 inner_last ;;
inner:
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; DEC LR12 1 ; BNE LR12 CR1 inner ;;
inner_last:
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ;;
    INC LR8 1 ; SET LR11 CR0 ; BNE LR10 CR0 chunk ;;
store:
    BGT.S LR7 LR15 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; ADD LR2 LR2 {{ cr.stride }}.H ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    ADD LR1 LR1 {{ cr.group_rows }} ; ADD LR3 LR3 {{ cr.k_config }}.L ; DEC LR4 1 ;;
normalize:
    BLT.S LR3 LR15 normalized ;;
    DEC LR3 128 ; INC LR0 1 ; B normalize ;;
normalized:
    BNE LR4 CR0 head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; DEC LR7 128 ; INC LR6 1 ; B tile ;;
