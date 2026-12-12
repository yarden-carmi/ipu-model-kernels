    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ; DEC LR14 1 ; SET LR10 LR12 ;;
    ADD LR13 LR12 LR12 ;;
channel:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    SET LR9 CR0 ; ADD LR4 LR15 {{ cr.bias_offset }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR10 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR13 ; INC LR4 1 ;;
pixel:
    SET LR4 LR15 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR6 1{% if k > 128 %} ; SET LR3 LR2{% endif %} ;;
{% if k > 128 %}
    INC LR3 1 ;;
chunk:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 LR14 chunk ;;
{% endif %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ; INC LR2 {{ (k + 127) // 128 }} ;;
    BNE LR7 LR12 no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR7 CR0 ;;
no_store:
    BNE LR9 {{ cr.group_last }} group_continue ;;
    SET LR9 CR0 ; BEQ LR7 CR0 group_continue_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR7 CR0 ; B group_continue_done ;;
group_continue:
    INC LR9 1 ;;
group_continue_done:
    INC LR11 1 ; BLT.S LR11 {{ cr.pixel_end }} pixel ;;
next_channel:
    ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} channel ;;
    HALT ;;
