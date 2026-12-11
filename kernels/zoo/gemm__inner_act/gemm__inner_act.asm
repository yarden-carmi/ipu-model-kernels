{# Process one packed output group, gathering each spatial element in place. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR15 CR0 ;;
    SET LR14 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR3 32 ;;
    INC LR1 128 ;;
channel:
    SET LR9 CR0 ; SET LR10 CR0 ;;
group:
    SET LR5 LR14 ; SET LR11 CR0 ; SET LR12 CR0 ;;
spatial_y:
    SET LR7 CR0 ;;
pixel:
    SET LR4 LR15 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR11 {{ cr.one }}.L ;;
    SET LR2 LR10 ; SET LR6 CR0 ;;
tap:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.channel_stride }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; INC LR6 1 ; BLT.S LR6 LR13 tap ;;
    INC LR11 1 ; INC LR7 1 ;;
    BLT.S LR11 LR1 no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR11 CR0 ;;
    INC LR5 1 ;;
no_store:
    BLT.S LR7 {{ cr.pixel_last }} pixel ;;
    INC LR10 1 ; INC LR12 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.k_last }} maybe_y ;;
    B end_group ;;
maybe_y:
    BLT.S LR12 LR3 spatial_y ;;
end_group:
    BEQ LR11 CR0 no_partial ;;
    BLT.S LR9 {{ cr.k_last }} full_partial ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    B partial_done ;;
full_partial:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
partial_done:
    INC LR5 1 ;;
no_partial:
    ADD LR14 LR14 {{ cr.group_rows }} ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ;;
pad_rows:
    BLT.S LR5 LR14 pad_store ;;
    B pad_done ;;
pad_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B pad_rows ;;
pad_done:
    BLT.S LR9 {{ cr.k_last }} group ;;
    ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} channel ;;
    HALT ;;
