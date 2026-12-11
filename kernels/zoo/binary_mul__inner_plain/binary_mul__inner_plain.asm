    SET LR0 CR0 ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_and_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_and_tail }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_and_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_and_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; BLT.S LR4 LR7 scale_loop ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_and_tail }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 {{ cr.batch_channels }}.H ; DEC LR2 1 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
column:
    SET LR6 CR0 ;;
channel:
    SET LR8 CR0 ;;
chunk:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; ADDB LRD10 LR5 ;;
    SET LR9 CR0 ; SET LR14 LR1 ;;
    ADD LR14 LR14 LR8 ;;
    ADD LR14 LR14 LR4 ;;
    SET LR15 CR0 ;;
gather:
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.ds_and_tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR14 LR14 {{ cr.chunks }} ; INC LR9 1 ; ADD LR8 LR8 {{ cr.chunks }} ;;
    ADDBI LRD12 1 ; BEQ LR8 {{ cr.plane_rows }} last_store ;;
    BLT.S LR9 {{ cr.ds_and_tail }}.H gather ;;
    BLT.S LR8 {{ cr.plane_rows }} store_full ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail1 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B next_channel ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_and_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B chunk ;;
next_channel:
    ADD LR1 LR1 {{ cr.plane_rows }} ; INC LR6 1 ;;
    BLT.S LR6 LR7 channel ;;
    SUB LR1 LR1 {{ cr.batch_rows }} ; INC LR3 1 ; INC LR5 1 ;;
    BEQ LR3 {{ cr.width }} next_batch ;;
    BLT.S LR5 {{ cr.ds_and_tail }}.H column ;;
    SET LR5 CR0 ; INC LR4 1 ; B column ;;
next_batch:
    ADD LR1 LR1 {{ cr.batch_rows }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.batch_channels }}.L batch ;;
    HALT ;;
