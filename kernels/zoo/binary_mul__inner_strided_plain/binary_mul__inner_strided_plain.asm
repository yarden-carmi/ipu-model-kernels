    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
batch:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 LR8 ;;
height:
    SET LR3 CR0 ; SET LR4 LR11 ;;
channel:
    LD.MULT R0 LR4 {{ cr.in1 }} ; SET LR5 CR0 ;;
{% if (in0_d3 + 127) // 128 > 1 %}
width:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR5 {{ cr.width_end }} last_width ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.width_end }} width ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
last_width:
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; ADD LR4 LR4 {{ cr.iblocks }} ;;
    INC LR6 1 ;;
    BLT.S LR6 LR13 no_wrap ;;
    SET LR6 CR0 ; SUB LR1 LR1 LR15 ; B stepped ;;
no_wrap:
    ADD LR1 LR1 {{ cr.input_step }} ;;
stepped:
    INC LR3 1 ; BLT.S LR3 {{ cr.channel_end }} channel ;;
    INC LR9 1 ; INC LR10 1 ; BLT.S LR9 {{ cr.height_end }} next_height ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ; INC LR7 1 ; BLT.S LR7 {{ cr.batch_end }} batch ;;
    HALT ;;
next_height:
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR10 LR12 height ;;
    SET LR10 CR0 ; INC LR11 1 ; B height ;;
