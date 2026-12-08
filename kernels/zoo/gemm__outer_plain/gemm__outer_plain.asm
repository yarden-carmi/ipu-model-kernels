{# Dot products read the producer's channel-lane rows in place. #}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    DEC LR10 1 ; SET LR1 {{ cr.batches }} ;;
batch:
    SET LR6 {{ cr.channels }} ; SET LR15 CR0 ;;
channel:
    SET LR13 CR0 ; SET LR11 {{ cr.groups }} ;;
tile:
    SET LR7 LR15 ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR14 LR13 ; SET LR3 CR0 ;;
    DEC LR3 1 ; DEC LR4 1 ; SET LR8 CR0 ;;
    INC LR8 {{ 4 * out0_d3 }} ;;
    BNE LR11 CR1 pixels ;;
    SET LR8 LR12 ;;
pixels:
{% if k <= 128 %}
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ; INC LR3 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 pixel_last ;;
pixel_fast:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ; DEC LR8 1 ;;
    INC LR3 1 ; BNE LR8 CR0 pixel_fast ;;
pixel_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ;;
{% else %}
    SET LR5 {{ cr.blocks }} ; SET LR9 LR7 ; INC LR3 1 ;;
blocks:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR9 {{ cr.w }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT R0 LR9 {{ cr.w }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; DEC LR5 1 ;;
    BNE LR5 CR0 blocks ;;
    DEC LR8 1 ;;
    BNE LR8 CR0 pixels ;;
{% endif %}
    BNE LR11 CR1 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tile_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
stored:
    ADD LR13 LR13 LR2 ; DEC LR11 1 ;;
    BNE LR11 CR0 tile ;;
    ADD LR15 LR15 {{ cr.weight_step }} ; DEC LR6 1 ;;
    BNE LR6 CR0 channel ;;
    ADD LR14 LR14 {{ cr.batch }} ; DEC LR1 1 ;;
    BNE LR1 CR0 batch ;;
    HALT ;;
