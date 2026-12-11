{# One output channel and spatial row at a time. The input is channel-lane
   packed, so each pixel is a dot product reduced into its spatial lane. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ; DEC LR14 1 ;;
channel:
    SET LR9 CR0 ; SET LR10 CR0 ;;
spatial_y:
    SET LR2 LR10 ; SET LR7 CR0 ; SET LR12 CR0 ;;
pixel:
    SET LR4 LR15 ; SET LR6 CR0 ;;
    DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR6 1{% if k > 128 %} ; SET LR3 LR2{% else %} ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endif %} ;;
{% if k > 128 %}
    INC LR3 1 ;;
chunk:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 LR14 chunk ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ; INC LR2 {{ (k + 127) // 128 }} ; INC LR12 1 ; BLT.S LR12 {{ cr.pixel_last }} check_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR10 LR10 LR1 ; INC LR9 1 ; BLT.S LR9 {{ cr.k_last }} spatial_y ;;
    ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} channel ;;
    HALT ;;
check_full:
    BLT.S LR7 {{ cr.lanes }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR7 CR0 ; B pixel ;;
