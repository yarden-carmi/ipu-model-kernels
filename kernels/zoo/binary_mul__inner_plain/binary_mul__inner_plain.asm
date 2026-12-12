    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    SET LR3 CR0 ;;
    INC LR3 64 ;;
    BEQ {{ cr.width }} LR3 scalar_ready ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
scalar_ready:
    SET LR1 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
spatial_row:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;;
pixel:
    SET LR2 LR12 ; SET LR8 CR0 ;;
channel_block:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
channel:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.plane }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ; INC LR13 1 ; BEQ LR8 {{ cr.channels }} last_block ;;
    BLT.S LR13 LR14 channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B channel_block ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; INC LR15 1 ;;
    BEQ LR3 {{ cr.width }} row_done ;;
    BEQ LR15 LR14 next_chunk ;;
    ADDBI LRD4 1 ; B pixel ;;
next_chunk:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    INC LR12 1 ; B pixel ;;
row_done:
    INC LR12 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.height }} spatial_row ;;
    SET LR9 CR0 ; SET LR8 CR1 ; INC LR10 1 ;;
    BEQ LR8 {{ cr.channels }} batch_ready ;;
batch_advance:
    ADD LR12 LR12 {{ cr.plane }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.channels }} batch_advance ;;
batch_ready:
    BLT.S LR10 LR11 spatial_row ;;
    HALT ;;
