{% set tiles = (in0_d3 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 {{ tiles }} ; DEC LR3 1 ; SET LR15 CR0 ;;
channel:
    SET LR13 CR0 ; SET LR5 CR0 ;;
column:
    SET LR11 LR1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
    {% if tiles == 1 %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 1 ; SET LR9 LR5 ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 1 ; INC LR9 127 ;;
    INC LR9 2 ;;
    {% if out0_d2 > 1 %}
pipeline_row:
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 129 ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 1 ; BLT.S LR6 {{ cr.outbeforetail }} pipeline_row ;;
    {% endif %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 129 ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    {% else %}
    {% if tiles == 2 %}
    {# Select the input tile for this output column. #}
    BLT.S LR5 {{ cr.lane128 }} tile_ready ;;
    INC LR11 1 ;;
tile_ready:
    SET LR6 LR6 ;;
    {% endif %}
row:
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ; SET LR9 LR5 ;;
    {% if tiles == 2 %}
    BLT.S LR9 {{ cr.lane128 }} lane_ready ;;
    DEC LR9 128 ;;
lane_ready:
    {% endif %}
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; DEC LR9 127 ; INC LR6 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 127 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 1 ; BLT.S LR6 {{ cr.outheight }} row ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR13 1 ; INC LR5 2 ;;
    BLT.S LR13 {{ cr.outwidth }} column ;;
    ADD LR1 LR1 LR14 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} channel ;;
    HALT ;;
