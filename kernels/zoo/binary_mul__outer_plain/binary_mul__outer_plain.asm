{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    BEQ {{ cr.in0_d1 }} CR1 single_batch ;;
batch:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
height:
    SET LR5 CR0 ; SET LR4 LR10 ;;
width:
    SET LR6 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
channel:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ;;
    INC LR6 1 ;;
    BEQ LR6 {{ cr.in0_d1 }} last_channel ;;
    ADDBI LRD12 1 ;;
    BLT.S LR6 LR9 channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    SET LR6 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ; B channel ;;
last_channel:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR5 LR15 width ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.in0_d2 }} height ;;
    ADD LR1 LR1 LR7 ; INC LR0 1 ;;
    BLT.S LR0 LR8 batch ;;
    HALT ;;
single_batch:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
single_height:
    SET LR5 CR0 ; SET LR4 LR10 ;;
single_width:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR12 CR0 ; SET LR13 CR0 ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR5 1 ;;
    INC LR3 1 ; BLT.S LR5 LR15 single_width ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 single_same_chunk ;;
    INC LR10 1 ;;
single_same_chunk:
    BLT.S LR2 {{ cr.in0_d2 }} single_height ;;
    ADD LR1 LR1 LR7 ; INC LR0 1 ;;
    BLT.S LR0 LR8 single_batch ;;
    HALT ;;
