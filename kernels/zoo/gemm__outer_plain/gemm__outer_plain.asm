    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
batch:
    SET LR3 CR0 ;;
height:
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 CR0 ;;
width_tile:
    SET LR7 LR2 ; SET LR9 CR0 ;;
    SET LR11 {{ cr.width }} ;;
{% if out0_d3 > 128 %}
    SET LR11 CR0 ; INC LR11 128 ;;
    BLT.S LR6 LR10 tile_ready ;;
    SET LR11 LR13 ;;
tile_ready:
{% endif %}
pixel:
    SET LR8 LR5 ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.full }}.L ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% for c in range((k + 127) // 128) %}
{% if c > 0 %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L ; INC LR7 1 ;;
{% endfor %}
    INC LR9 1 ;;
    BLT.S LR9 LR11 pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR2 LR2 LR14 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.width_tiles }} width_tile ;;
    SUB LR2 LR2 {{ cr.row_step }} ; ADD LR5 LR5 {{ cr.weight_step }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.n }} channel ;;
    ADD LR2 LR2 {{ cr.row_step }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.height }} height ;;
    INC LR12 1 ;;
    BLT.S LR12 LR15 batch ;;
    HALT ;;
