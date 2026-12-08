    LD.LUT 0 {{ cr.lut_reciprocal }} LR0 ;;
    INC LR1 1 ; LD.LUT 1 {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ; LD.LUT 2 {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ; LD.LUT 3 {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ; LD.LUT 4 {{ cr.lut_reciprocal }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar_ds }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ;;
    DEC LR8 1 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
batch:
    SET LR5 CR0 ;;
channel:
    SET LR6 CR0 ; SET LR9 LR4 ;;
plane:
    SET LR7 CR0 ; SET LR1 LR9 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if (out0_d2 + 127) // 128 > 1 %}
chunk:
    MULT.RC.VE LR0 LR5 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    INC LR7 1 ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; BLT.S LR7 {{ cr.chunk_limit }} chunk ;;
{% endif %}
    MULT.RC.VE LR0 LR5 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR6 1 ; ADD LR9 LR9 {{ cr.in_stride }} ; BLT.S LR6 LR15 plane ;;
    ADD LR4 LR4 {{ cr.chunks }} ; INC LR5 1 ; BLT.S LR5 LR14 channel ;;
    ADD LR4 LR4 LR12 ; INC LR10 1 ; BLT.S LR10 LR13 batch ;;
    HALT ;;
