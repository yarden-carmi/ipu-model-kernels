    SET LR11 {{ cr.channels }} ; SET LR14 CR0 ; DEC LR9 1 ;;
    INC LR14 128 ;;
channel:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
column:
    ADD LR4 LR1 LR3 ; SET LR5 LR2 ; SET LR6 CR0 ;;
    SET LR7 {{ cr.out0_d2 }} ; SET LR8 {{ cr.pack }} ;;
height:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR13 LR5 ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R1 LR4 {{ cr.in1 }} ; INC LR13 128 ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; DEC LR7 1 ; DEC LR8 1 ;;
    INC LR6 1 ;;
    BEQ LR7 CR0 last_height ;;
    BEQ LR6 LR14 store_full ;;
next_height:
    BEQ LR8 CR0 next_group ;;
    ADD LR5 LR5 LR15 ; B height ;;
next_group:
    ADD LR4 LR4 {{ cr.blocks }} ; SET LR5 LR2 ; SET LR8 {{ cr.pack }} ; B height ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; SET LR6 CR0 ; B next_height ;;
last_height:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; INC LR10 1 ; INC LR2 1 ;;
    {% if out0_d3 > 128 %}
    BNE LR2 LR14 no_wrap ;;
    SET LR2 CR0 ; INC LR3 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR10 LR15 column ;;
    ADD LR1 LR1 {{ cr.channelstep }} ; DEC LR11 1 ;;
    BNE LR11 CR0 channel ;;
    HALT ;;
