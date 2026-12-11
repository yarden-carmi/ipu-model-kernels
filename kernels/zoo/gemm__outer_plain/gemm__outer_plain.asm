{% macro dot_chunk() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ;;
{% endmacro %}
    SET LR5 CR0 ; SET LR9 CR0 ; SET LR14 LR0 ;;
    DEC LR5 1 ; SET LR0 CR0 ;;
channel:
    SET LR10 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR12 CR0 ; SET LR13 LR11 ;;
xloop:
    SET LR15 CR0 ; SET LR3 LR13 ;;
tile:
    SET LR1 CR0 ;
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ;;
pixel:
    SET LR2 LR3 ; SET LR4 LR14 ;;
    DEC LR2 1 ; DEC LR4 1 ;;
{% for chunk in range((k + 127) // 128) %}
    {{ dot_chunk() }}
{% endfor %}
    INC LR1 1 ; INC LR15 1 ;;
    ADD LR3 LR3 {{ cr.y_step }} ; BEQ LR15 {{ cr.height }} tile_done ;;
    BLT.S LR1 LR6 pixel ;;
tile_done:
{% if out0_d2 % 128 %}
    BEQ LR15 {{ cr.height }} last_tile ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    BLT.S LR15 {{ cr.height }} tile ;;
    B xdone ;;
{% if out0_d2 % 128 %}
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
xdone:
    ADD LR13 LR13 {{ cr.chunks }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.width }} xloop ;;
    ADD LR11 LR11 {{ cr.batch_step }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.batches }} batch ;;
    ADD LR14 LR14 {{ cr.weight_step }} ; INC LR9 2 ;;
    BLT.S LR9 LR8 channel ;;
    HALT ;;
