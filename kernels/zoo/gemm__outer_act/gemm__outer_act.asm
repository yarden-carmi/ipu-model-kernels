    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR9 CR0 ; DEC LR14 1 ;;
spatial_y:
    SET LR11 CR0 ; SET LR2 LR10 ;;
pixel_group:
    SET LR7 CR0 ; SET LR13 CR0 ;;
pixel:
    SET LR15 CR0 ; SET LR8 CR0 ;;
channel:
    SET LR4 LR15 ; SET LR6 CR0 ;;
    DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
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
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ; ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR8 1 ;;
    BNE LR7 LR12 no_full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR7 CR0 ;;
no_full_store:
    BLT.S LR8 {{ cr.channel_last }} channel ;;
    INC LR11 1 ; INC LR13 1 ; INC LR2 {{ (k + 127) // 128 }} ;;
    BEQ LR13 CR1 second_pixel ;;
    B finish_group ;;
second_pixel:
    BLT.S LR11 {{ cr.pixel_last }} pixel ;;
    BEQ LR7 CR0 zero_padding ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
zero_padding:
{% for i in range((2 * n + 127) // 128 - (n + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.height }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
    B end_group ;;
finish_group:
    BEQ LR7 CR0 end_group ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
end_group:
    BLT.S LR11 {{ cr.pixel_last }} pixel_group ;;
    ADD LR10 LR10 LR1 ; INC LR9 1 ; BLT.S LR9 {{ cr.k_last }} spatial_y ;;
    HALT ;;
