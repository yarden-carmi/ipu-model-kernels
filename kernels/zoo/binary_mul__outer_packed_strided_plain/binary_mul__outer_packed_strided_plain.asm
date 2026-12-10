    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; BLT.S LR4 {{ cr.scalar_last }} scale_loop ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR1 CR0 ; SET LR3 CR0 ; DEC LR2 1 ;;
batch:
    SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.last }} CR0 lastrow ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ cr.looplimit }} loop ;;
lastrow:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.skip }} ; BLT.S LR3 LR15 batch ;;
    HALT ;;
