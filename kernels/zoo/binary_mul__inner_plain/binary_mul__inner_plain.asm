{# Construct the coefficient, then stream rows in the handed layouts. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    BNE {{ lr.in0_d0 }} CR1 general ;;
    BNE {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H general ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ lr.rows }} CR0 dense_last ;;
    DEC LR3 1 ;;
dense_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ lr.last_row }} dense_loop ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
dense_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
general:
    SET LR4 CR0 ; SET LR6 {{ lr.channel_skip }} ; SET LR7 CR0 ;;
batch:
    SET LR5 CR0 ;;
channel:
    SET LR8 CR0 ;;
spatial:
    SET LR9 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR9 1 ;;
    BEQ LR9 {{ cr.input_chunks }} tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR1 1 ; INC LR3 1 ; B chunk ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR1 1 ; INC LR3 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.in0_d2 }} spatial ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ lr.in0_d1 }} next_channel ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ lr.in0_d0 }} next_batch ;;
    HALT ;;
next_channel:
    ADD LR3 LR3 LR6 ; B channel ;;
next_batch:
    ADD LR7 LR7 {{ lr.input_plane }} ;;
    SET LR3 LR7 ; B batch ;;
