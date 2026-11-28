{# The left input is a view whose query axis interleaves heads in the
   stored tensor.  Walk the packed lane index and its pair-of-planes row. #}
    SET LR15 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
group:
    SET LR1 {{ cr.heads }} ;;
head:
    SET LR6 {{ cr.m_pair }}.L ; SET LR3 {{ cr.heads }} ; SET LR2 LR15 ;;
    SUB LR3 LR3 LR1 ;;
query:
    SET LR7 {{ cr.tiles }} ;;
tile:
    SET LR8 LR2 ; SET LR10 LR3 ;;
lane_row:
    BLT.S LR10 LR13 lane_ready ;;
    DEC LR10 128 ; INC LR8 1 ; B lane_row ;;
lane_ready:
    SET LR9 LR4 ; SET LR11 {{ cr.k }} ; MULT.VE LR12 CR0 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
pair_key:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR12 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR12 LR10 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BEQ LR11 CR1 store ;;
    ADD LR8 LR8 {{ cr.b_head }}.H ; ADD LR9 LR9 {{ cr.strides }}.L ; ADD LR10 LR10 {{ cr.m_pair }}.H ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR12 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR12 LR10 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ;;
    SUB LR8 LR8 {{ cr.b_head }}.H ; SUB LR10 LR10 {{ cr.m_pair }}.H ;;
    ADD LR8 LR8 {{ cr.strides }}.H ; ADD LR9 LR9 {{ cr.strides }}.L ; BGT.S LR11 CR0 pair_key ;;
store:
    BLE.S LR7 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR4 1 ; DEC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    SUB LR4 LR4 {{ cr.tiles }} ; ADD LR3 LR3 {{ cr.heads }} ;;
    INC LR4 1 ;;
    DEC LR6 1 ; BLT.S LR3 {{ cr.lane_limit }} next_query ;;
    SUB LR3 LR3 {{ cr.lane_limit }} ; ADD LR2 LR2 {{ cr.block_rows }} ;;
next_query:
    BGT.S LR6 CR0 query ;;
    ADD LR4 LR4 {{ cr.b_head }}.L ; DEC LR1 1 ;;
    BGT.S LR1 CR0 head ;;
    SET LR15 LR2 ; ADD LR4 LR4 LR14 ; DEC LR0 1 ;;
    BGT.S LR0 CR0 group ;;
    HALT ;;
