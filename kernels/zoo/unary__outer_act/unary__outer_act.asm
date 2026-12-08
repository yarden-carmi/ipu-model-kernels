    SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.LUT 0 {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ; LD.LUT 1 {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ; LD.LUT 2 {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ; LD.LUT 3 {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_reciprocal }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.recip_ds }}.L {{ cr.qf_in1 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
batch_loop:
    SET LR4 CR0 ; SET LR5 LR2 ;;
channel_loop:
    SET LR6 CR0 ; SET LR7 LR5 ;;
element_loop:
    SET LR8 CR0 ; SET LR9 LR7 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    DEC LR9 1 ;;
{% if (out0_d2 + 127) // 128 > 1 %}
chunk_loop:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ; INC LR9 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR8 LR13 chunk_loop ;;
{% endif %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ; INC LR9 1 ;;
    ADD LR7 LR7 {{ cr.plane }} ; INC LR6 1 ;;
    BLT.S LR6 LR14 element_loop ;;
    ADD LR5 LR5 {{ cr.chunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d1 }} channel_loop ;;
    ADD LR2 LR2 LR12 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d0 }} batch_loop ;;
    HALT ;;
