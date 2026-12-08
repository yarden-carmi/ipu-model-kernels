{% set tiles = (in0_d3 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; DEC LR3 1 ; DEC LR1 {{ tiles }} ;;
column:
    SET LR13 CR0 ; SET LR2 LR1 ;;
row:
    SET LR11 LR2 ; SET LR15 CR0 ;;
    {% if tiles == 2 %}
    BLT.S LR5 {{ cr.lane128 }} tile_ok ;;
    INC LR11 1 ;;
tile_ok:
    SET LR11 LR11 ;;
    {% endif %}
channel_block:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
channel:
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ; SET LR9 LR5 ;;
    {% if tiles == 2 %}
    BLT.S LR9 {{ cr.lane128 }} lane_ok ;;
    DEC LR9 128 ;;
lane_ok:
    {% endif %}
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; INC LR15 1 ; ADD LR11 LR11 LR14 ;;
    BGE.S LR15 {{ cr.rows }} last_block ;;
    BLT.S LR6 {{ cr.lastlane }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BEQ LR0 LR0 channel_block ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR2 {{ 2 * tiles }} ; INC LR13 1 ; BLT.S LR13 {{ cr.outheight }} row ;;
    INC LR5 2 ; BLT.S LR5 {{ cr.width }} column ;;
    HALT ;;
