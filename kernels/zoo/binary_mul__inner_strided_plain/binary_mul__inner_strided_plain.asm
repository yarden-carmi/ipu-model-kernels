    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR3 CR0 ;;
channel:
    SET LR4 LR1 ; SET LR5 CR0 ; SET LR6 CR0 ;;
{% if in0_d2 <= 128 and in0_d3 <= 128 %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
fast_height:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR4 LR4 {{ cr.rowstep }} ; INC LR5 1 ; INC LR6 1 ; BLT.S LR5 LR14 fast_height ;;
{% else %}
height:
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR7 CR0 ;;
row:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR8 CR0 ;;
chunk:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d3 % 128 == 0 %}{{ cr.full }}.L{% else %}{{ cr.tail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; BLT.S LR8 {{ cr.chunks }} row ;;
    ADD LR4 LR4 {{ cr.rowstep }} ; INC LR5 1 ;;
    SUB LR4 LR4 {{ cr.chunks }} ;;
    INC.MODP2 LR6 CR1 7 ; BLT.S LR5 {{ cr.in0_d2 }} height_check ;;
    B channel_done ;;
height_check:
    BNE LR6 CR0 height ;;
    SET LR6 CR0 ; INC LR2 1 ; B height ;;
{% endif %}
channel_done:
    ADD LR1 LR1 {{ cr.chunks }} ; INC LR3 1 ;;
    ADD LR9 LR9 {{ cr.coeffchunks }} ;;
    SET LR2 LR9 ;;
    BLT.S LR3 {{ cr.in0_d1 }} channel ;;
    ADD LR1 LR1 {{ cr.plane }} ; DEC LR15 1 ;;
    SUB LR1 LR1 {{ cr.rowstep }} ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
