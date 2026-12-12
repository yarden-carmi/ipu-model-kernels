    LD.LUT 0 CR0 LR15 ;;
    LD.LUT 1 CR0 LR15 ; INC LR15 1 ;;
    LD.LUT 2 CR0 LR15 ; INC LR15 1 ;;
    LD.LUT 3 CR0 LR15 ; INC LR15 1 ;;
    LD.LUT 4 CR0 LR15 ; INC LR15 1 ;;
    SET LR14 CR0 ; SET LR0 CR0 ;;
    MULT.VE LR14 CR0 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{cr.ds_pair}}.H {{cr.qf_in0}}.L {{cr.scalar}} LR14 ;;
    LD.MULT R0 LR14 {{cr.scalar}} ;;
    MULT.VE LR14 CR1 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    {% for i in range(6) %}
    MULT.VE LR14 CR1 0 LR14 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{cr.qf_in0}}.L {{cr.scalar}} LR14 ;;
    LD.MULT R0 LR14 {{cr.scalar}} ; SET LR3 CR0 ; SET LR2 CR0 ;;
    SET LR1 LR10 ; DEC LR2 1 ; BEQ LR9 CR1 stream_setup ;;
loop:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR3 1 ;;
    BEQ LR3 LR9 tail ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; B loop ;;
tail:
    MULT.RC.VE LR0 LR14 0 LR0 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; SET LR3 CR0 ; BLT.S LR2 LR8 loop ;;
    HALT ;;
stream_setup:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; BLT.S LR8 CR0 stream_last ;;
stream:
    MULT.RC.VE LR0 LR14 0 LR0 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 LR8 stream ;;
stream_last:
    MULT.RC.VE LR0 LR14 0 LR0 {{cr.ds_pair}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    HALT ;;
