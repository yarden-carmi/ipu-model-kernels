{# Generate the model scalar, then transpose directly while multiplying. #}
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
    {% if in0_d0 == 1 and in0_d3 % 128 == 0 and in0_d1 * in0_d2 * (in0_d3 // 128) > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
fast_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.stream_last }} fast_loop ;;
    HALT ;;
    {% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ;;
batch_loop:
    SET LR5 CR0 ; SET LR6 LR10 ;;
channel_loop:
    SET LR3 LR6 ; SET LR7 CR0 ;;
row_loop:
    SET LR9 CR0 ;;
chunk_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BLT.S LR9 LR13 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.stream_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR1 1 ; INC LR3 1 ; BLT.S LR9 LR13 chunk_loop ;;
    INC LR7 1 ;; BLT.S LR7 LR15 row_loop ;;
    ADD LR6 LR6 LR12 ;
    INC LR5 1 ;;
    {# Output channels are separated by all batches. #}
    SET LR8 CR1 ;;
channel_stride:
    BEQ LR8 LR14 channel_done ;;
    ADD LR6 LR6 LR12 ; INC LR8 1 ; B channel_stride ;;
channel_done:
    BLT.S LR5 {{ cr.channels }} channel_loop ;;
    ADD LR10 LR10 LR12 ; INC LR4 1 ;; BLT.S LR4 LR14 batch_loop ;;
    HALT ;;
    {% endif %}
