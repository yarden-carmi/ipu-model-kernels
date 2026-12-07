{# The merge view traverses groups of in0_d3 contiguous features.  Track
   the physical head and row while streaming those groups in view order. #}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
tile:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR6 LR11 ;;
row:
    SET LR5 LR12 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR14 CR0 ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ;;
group:
    SET LR4 LR8 ; SET LR15 CR0 ;;
feature:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR15 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; BLT.S LR15 LR2 feature ;;
    INC LR9 1 ; INC LR10 1 ; INC LR14 1 ;;
    BNE LR9 LR1 group_no_tile ;;
    SET LR9 CR0 ; INC LR8 1 ;;
group_no_tile:
    BNE LR10 LR3 group_no_head ;;
    SET LR10 CR0 ; SET LR9 CR0 ; ADD LR8 LR8 {{ cr.headstep }} ;;
group_no_head:
    BLT.S LR14 {{ cr.groups }} group ;;
    BNE LR11 {{ cr.lasttile }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
stored:
    ADD LR6 LR6 {{ cr.tiles }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.m }} row ;;
    ADD LR12 LR12 {{ cr.wstride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.tiles }} tile ;;
    HALT ;;
