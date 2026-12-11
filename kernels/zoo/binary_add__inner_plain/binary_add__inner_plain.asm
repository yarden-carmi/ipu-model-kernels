    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR6 CR0 ; SET LR12 CR0 ;;
    INC LR12 127 ;;
batch:
    SET LR3 CR0 ; SET LR2 CR0 ; SET LR7 LR6 ;;
channel:
    SET LR5 CR0 ; SET LR8 LR7 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
row:
    SET LR9 LR8 ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% if out0_d3 > 1 %}
gather:
    MULT.EE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; ADD LR9 LR9 {{ cr.blocks }} ; LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR10 1 ; BLT.S LR10 {{ cr.width_limit }} gather ;;
{% endif %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR11 LR1 ; INC LR10 1 ; BEQ LR5 {{ cr.height_limit }} last_row ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR5 1 ; ADD LR8 LR8 {{ cr.ystep }} ; INC LR1 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; B row ;;
last_row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR1 1 ;;
    INC LR3 1 ; INC LR2 1 ; BNE LR2 LR12 no_wrap ;;
    SET LR2 CR0 ; INC LR7 1 ;;
no_wrap:
    BLT.S LR3 {{ cr.channel_limit }} channel ;;
    ADD LR6 LR6 LR13 ; INC LR4 1 ; BLT.S LR4 {{ cr.batch_limit }} batch ;;
    HALT ;;
