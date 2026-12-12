    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR3 {{ cr.last_lane }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; BNE {{ cr.n }} LR9 row ;;
    BNE LR10 LR9 row ;;
    BEQ LR2 {{ cr.final_block_start }} pair_tail_limit ;;
pair_row:
    # Form the odd index alongside the even contribution. The second word
    # can advance the even index without changing its own MULT operand.
    # Check the physical row boundary here, using LR7 from the first word.
    # The 392-pair pack ends on a partial physical row, so these checks
    # cannot both fire. Both rollover paths still check the plane boundary.
    MULT.EE LR1 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; ADD LR11 LR1 CR1 ; INC LR7 1 ; INC LR2 1 ;;
    MULT.EE LR11 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.scalar }}.L ; INC LR1 2 ; INC LR12 1 ; INC LR14 1 ; BEQ LR7 LR8 pair_group ;;
    BEQ LR14 LR15 pair_packed ;;
pair_continue:
    BEQ LR12 LR13 pair_plane ;;
pair_output:
    # Branch on the old lane while advancing it; only check rows at stores.
    INC LR4 1 ; BLT.S LR4 LR3 pair_row ;;
    BNE LR2 {{ cr.rows }} pair_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
pair_plane:
    SET LR12 CR0 ;;
    BEQ LR7 CR0 pair_output ;;
    SET LR14 CR0 ;;
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ CR0 CR0 pair_output ;;
pair_packed:
    SET LR14 CR0 ;;
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ CR0 CR0 pair_continue ;;
pair_group:
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ CR0 CR0 pair_continue ;;
pair_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR4 CR0 ;;
    INC LR5 1 ; BNE LR2 {{ cr.final_block_start }} pair_row ;;
pair_tail_limit:
    SET LR3 {{ cr.tail_last_lane }} ; BEQ CR0 CR0 pair_row ;;
row:
    MULT.EE LR1 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; SET LR3 CR1 ; INC LR7 1 ; BEQ LR7 {{ cr.group }} first_group ;;
    BEQ LR1 {{ cr.last_lane }} first_wrap ;;
    INC LR1 1 ;;
first_continue:
    BEQ LR3 {{ cr.n }} row_done ;;
element:
    MULT.EE LR1 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.scalar }}.L ; INC LR3 1 ; INC LR7 1 ; BEQ LR7 {{ cr.group }} group_wrap ;;
    BEQ LR1 {{ cr.last_lane }} wrap ;;
    INC LR1 1 ; BLT.S LR3 {{ cr.n }} element ;;
    BEQ CR0 CR0 row_done ;;
first_wrap:
    SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ CR0 CR0 first_continue ;;
first_group:
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ CR0 CR0 first_continue ;;
group_wrap:
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BLT.S LR3 {{ cr.n }} element ;;
    BEQ CR0 CR0 row_done ;;
wrap:
    SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BLT.S LR3 {{ cr.n }} element ;;
row_done:
    INC LR4 1 ; INC LR2 1 ; BEQ LR4 {{ cr.last_lane }} store_full ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR4 CR0 ;;
    INC LR5 1 ; BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
