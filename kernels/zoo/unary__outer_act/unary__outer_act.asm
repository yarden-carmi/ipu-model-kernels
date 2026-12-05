    SET LR0 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
channel:
    SET LR10 LR8 ; SET LR15 CR0 ;;
batch:
    SET LR11 CR0 ;;
width:
    ADD LR12 LR10 LR11 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
height:
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR12 LR12 {{ cr.width }} ; INC LR14 1 ; BEQ LR14 {{ cr.height_last }} height_done ;;
    ADDBI LRD2 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ; B height ;;
height_done:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR11 1 ; INC LR13 1 ;;
    BLT.S LR11 {{ cr.width }} width ;;
    ADD LR10 LR10 {{ cr.batchstep }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches }} batch ;;
    INC LR9 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.channels }} check_chunk ;;
    HALT ;;
check_chunk:
    {% if in0_d1 > 128 %}
    {% set unused = 0 %}
    SET LR1 LR9 ; INC LR1 -128 ;;
    BLT.S LR1 CR0 channel ;;
    SET LR9 CR0 ; ADD LR8 LR8 {{ cr.chunkstep }} ;;
    {% endif %}
    B channel ;;
