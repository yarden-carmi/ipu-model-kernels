{# Dot products directly from K-lane input rows; bias initializes the tile. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR11 CR0 ;;
tile:
    SET LR8 {{ cr.row_count }} ;;
{% if in0_d1 > 128 and in0_d1 % 128 %}
    BNE LR11 LR13 tile_full ;;
    SET LR8 LR12 ;;
tile_full:
{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; SET LR4 LR1 ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 LR11 ;;
row:
    SET LR5 LR3 ; SET LR7 CR0 ;;
    INC LR5 1 ;;
chunk:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR4 1 ; INC LR5 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.chunks }} chunk ;;
    INC LR6 1 ; BLT.S LR6 LR8 row ;;
{% if in0_d1 > 128 and in0_d1 % 128 %}
    BNE LR11 LR13 store_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B store_done ;;
{% if in0_d1 > 128 and in0_d1 % 128 %}
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
store_done:
    INC LR2 1 ;;
    ADD LR11 LR11 {{ cr.tile_step }} ; BLT.S LR11 LR13 tile ;;
    ADD LR3 LR3 {{ cr.weight_step }} ; INC LR9 1 ; BLT.S LR9 {{ cr.last_n }} channel ;;
    ADD LR1 LR1 {{ cr.batch_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.batches }} batch ;;
    HALT ;;
