{# Compute one output channel and one row tile at a time. #}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    SET LR9 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
batch:
    SET LR13 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR11 CR0 ; SET LR10 LR14 ;;
tile:
    LD.MULT R1 LR12 {{ cr.w }} ; SET LR1 LR10 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    {% if out0_d1 % 128 %}BEQ LR11 {{ cr.tiles }} partial ;;
    B row_init ;;
partial:
    SET LR8 CR0 ;;
    INC LR8 {{ (out0_d1 - 1) % 128 + 1 }} ;;
row_init:
    {% endif %}
    MULT.VE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
row:
    SET LR3 LR12 ; SET LR4 {{ cr.chunks }} ;;
    INC LR3 1 ;;
    {% if (k + 127) // 128 <= 32 %}
    {% for chunk_index in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR1 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR3 1 ;;
    {% endfor %}
    {% else %}
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR1 1 ;;
    INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; DEC LR4 1 ;;
    BNE LR4 CR0 chunk ;;
    {% endif %}
    INC LR2 1 ;;
    BLT.S LR2 LR8 row ;;
    {% if out0_d1 % 128 %}BEQ LR11 {{ cr.tiles }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; B stored ;;
store_tail:
    {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
stored:
    INC LR15 1 ;;
    ADD LR10 LR10 {{ cr.tile_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.tiles }} tile ;;
    ADD LR12 LR12 {{ cr.weight_step }} ; INC LR13 1 ; BLT.S LR13 {{ cr.last_n }} channel ;;
    ADD LR14 LR14 {{ cr.batch_step }} ; INC LR9 1 ; BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
