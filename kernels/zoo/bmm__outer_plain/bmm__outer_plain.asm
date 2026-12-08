{# A is laid out as [group, head, k, m-tile]. B is row-major
   in its stored shape. Retain the original group/head/row/tile traversal. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 {{ cr.mh }}.H ;;
head:
    SET LR5 {{ cr.mh }}.L ; SET LR12 CR0 ;;
row:
    SET LR6 LR2 ; SET LR7 {{ cr.n }} ;;
tile:
    SET LR8 LR0 ; SET LR9 LR6 ; SET LR10 {{ cr.k_config }}.L ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR11 LR7 ;;
    BLE.S LR11 LR15 width_ready ;;
    SET LR11 LR15 ;;
width_ready:
    ADD LR11 LR11 LR3 ;;
    BGT.S LR11 LR15 split_start ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
single_loop:
    MULT.RC.VE LR3 LR12 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; ADD LR8 LR8 {{ cr.stride }}.H ; BEQ LR10 CR1 store ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.stride }}.L ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; B single_loop ;;
split_start:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    LD.MULT.CYCLIC LR9 {{ cr.b_next }} LR15 ;;
split_loop:
    MULT.RC.VE LR3 LR12 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; ADD LR8 LR8 {{ cr.stride }}.H ; BEQ LR10 CR1 store ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.stride }}.L ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    LD.MULT.CYCLIC LR9 {{ cr.b_next }} LR15 ; B split_loop ;;
store:
    BGT.S LR7 LR15 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; DEC LR5 1 ; INC.MODP2 LR12 CR1 7 ; BEQ LR5 CR1 finish_head ;;
    BNE LR12 CR0 row ;;
    INC LR0 1 ; B row ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; DEC LR7 128 ; INC LR6 1 ; B tile ;;
finish_head:
    INC LR0 1 ;;
    SET LR11 {{ cr.k_config }}.L ;;
    DEC LR11 1 ;;
advance_head:
    BEQ LR11 CR0 head_advanced ;;
    ADD LR0 LR0 {{ cr.stride }}.H ; DEC LR11 1 ; B advance_head ;;
head_advanced:
    DEC LR4 1 ; ADD LR3 LR3 {{ cr.n }} ;;
    BEQ LR4 CR0 next_group ;;
normalize:
    BLT.S LR3 LR15 head ;;
    DEC LR3 128 ; INC LR2 1 ; B normalize ;;
next_group:
    ADD LR1 LR1 {{ cr.group_rows }} ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
    HALT ;;
