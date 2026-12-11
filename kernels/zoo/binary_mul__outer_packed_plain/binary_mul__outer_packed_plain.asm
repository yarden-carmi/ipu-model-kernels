{# Construct the scalar used by the original kernel, then gather the
   transposed output directly from the packed input. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    BNE LR11 CR0 coeff_one ;;
    BNE LR10 CR0 coeff_eighth ;;
    MULT.VE LR0 {{ cr.scale_a }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.scale_b }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B coeff_store ;;
coeff_one:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B coeff_store ;;
coeff_eighth:
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
coeff_store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    BEQ {{ cr.group_size }}.L CR1 short_copy_setup ;;
    BNE {{ cr.last_ds }}.L {{ cr.row_ds }}.L copy ;;
    BLT.S LR8 CR0 copy ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR2 CR0 ; DEC LR3 1 ;;
fast_copy:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR1 LR8 fast_copy ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
short_copy_setup:
    BLT.S LR8 CR0 copy ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR2 CR0 ; DEC LR3 1 ;;
short_copy:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR1 LR8 short_copy ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
copy:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    ADD LR4 LR2 CR1 ;;
    BNE LR4 {{ cr.group_size }}.L normal ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B advance ;;
normal:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
write_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
advance:
    INC LR1 1 ;;
    INC LR2 1 ;;
    BNE LR2 {{ cr.group_size }}.L count_done ;;
    SET LR2 CR0 ;;
count_done:
    BLT.S LR1 LR9 copy ;;
    HALT ;;
