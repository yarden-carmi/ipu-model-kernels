{# Gather one pixel per lane while applying the three affine terms. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR5 CR0 ;;
    INC LR2 128 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    DEC LR5 1 ;;
channel:
    LD.MULT.CYCLIC LR10 {{ cr.c0 }} LR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR10 {{ cr.c2 }} LR1 ; SET LR3 LR6 ;;
    LD.MULT.CYCLIC LR10 {{ cr.c1 }} LR2 ; SET LR13 CR0 ;;
    {% if in0_d2 > 128 %}
    SET LR15 LR6 ;;
channel_block:
    BLT.S LR15 {{ cr.lane_count }} channel_block_done ;;
    DEC LR15 128 ; INC LR13 1 ; BGE.S LR15 {{ cr.lane_count }} channel_block ;;
channel_block_done:
    SET LR3 LR15 ;;
    {% endif %}
batch:
    SET LR8 CR0 ; SET LR11 LR13 ;;
    {% if in0_d0 > 1 %}
    BEQ LR7 CR0 batch_base_done ;;
    {% for i in range(in0_d0 - 1) %}ADD LR11 LR11 LR14 ;;{% endfor %}
batch_base_done:
    NOP ;;
    {% endif %}
chunk_loop:
    SET LR4 LR11 ; SET LR9 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR9 1 ;;
pixel:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; INC LR9 1 ;;
    MULT.RC.VE LR1 LR3 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR9 {{ cr.pixel_limit }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; ADD LR11 LR11 LR12 ;;
    SET LR15 CR0 ;;
    INC LR15 {{ (out0_d2 + 127) // 128 }} ;;
    BLT.S LR8 LR15 chunk_loop ;;
    SET LR15 CR0 ;;
    INC LR15 {{ out0_d0 }} ; INC LR7 1 ;;
    BLT.S LR7 LR15 batch ;;
    SET LR15 CR0 ;;
    {% for i in range(out0_d1 // 128) %}INC LR15 128 ;; {% endfor %}
    INC LR15 {{ out0_d1 % 128 }} ;;
    INC LR6 1 ; INC LR10 1 ;;
    BLT.S LR6 LR15 channel ;;
    HALT ;;
