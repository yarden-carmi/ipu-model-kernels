{% if broadcast == 'row' and in0_d3 <= 128 and in1_d1 == 1 and in1_d2 == in0_d2 and in1_d0 == 1 and in0_d0 == 1 and in0_d2 > 1 %}
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
fast_channel:
    SET LR0 LR7 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ;;
fast_spatial:
    LD.MULT R0 LR1 {{ cr.in1 }} ; ADD LR0 LR0 {{ cr.input_step }} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR11 fast_spatial ;;
    ADD LR7 LR7 LR12 ; INC LR3 1 ; BLT.S LR3 {{ cr.channel_limit }} fast_channel ;;
    HALT ;;
{% else %}
    SET LR2 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR7 LR5 ; SET LR8 LR6 ;;
channel:
    SET LR4 CR0 ; SET LR0 LR7 ; SET LR1 LR8 ;;
spatial:
    SET LR9 CR0 ; SET LR13 LR0 ; SET LR14 LR1 ;;
chunk:
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR15 ;;
    LD.MULT R0 LR14 {{ cr.in1 }} ;;
{% if broadcast == 'col' or broadcast == 'scalar' %}
    MULT.RC.VE LR15 LR15 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR13 1 ; INC LR9 1 ; BLT.S LR9 LR10 chunk ;;
{% else %}
    INC LR14 1 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR13 1 ; INC LR9 1 ; BLT.S LR9 LR10 chunk ;;
{% endif %}
    ADD LR0 LR0 {{ cr.input_step }} ; INC LR4 1 ;
{% if in1_d2 > 1 %}    ADD LR1 LR1 LR12 ;{% endif %}
    BLT.S LR4 LR11 spatial ;;
    ADD LR7 LR7 LR12 ; INC LR3 1 ;
{% if in1_d1 > 1 %}    ADD LR8 LR8 {{ cr.in1_channel }} ;{% endif %}
    BLT.S LR3 {{ cr.channel_limit }} channel ;;
    ADD LR5 LR5 {{ cr.input_batch }} ;
{% if in1_d0 > 1 %}    ADD LR6 LR6 {{ cr.in1_batch }} ;{% endif %}
    BLT.S LR5 {{ cr.input_end }} batch ;;
    HALT ;;
{% endif %}
