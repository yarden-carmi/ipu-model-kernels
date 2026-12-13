    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
batch:
    SET LR5 CR0 ; SET LR6 LR3 ;;
block:
    SET LR9 CR0 ; SET LR8 CR0 ; SET LR11 LR6 ;;
column:
    SET LR0 LR11 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    ADDB LRD12 LR8 ;;
channel:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; INC LR1 1 ; ADD LR0 LR0 {{ cr.width }} ;;
{% if in0_d1 % 128 %}
    ADDBI LRD14 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.blocks }} full_block ;;
    DEC LR5 1 ;;
    BLT.S LR1 LR10 channel ;;
    B store_tail ;;
full_block:
    DEC LR5 1 ;;
{% endif %}
{% if in0_d1 % 128 == 0 %}
    ADDBI LRD14 1 ; BLT.S LR1 {{ cr.full_count }} channel ;;
{% else %}
    BLT.S LR1 {{ cr.full_count }} channel ;;
{% endif %}
store_tail:
{% if in0_d1 % 128 %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.blocks }} store_full ;;
    DEC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    B stored ;;
store_full:
    DEC LR5 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
stored:
    ADD LR4 LR4 {{ cr.blocks }} ; INC LR9 1 ; INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 no_chunk ;;
    INC LR11 1 ;;
no_chunk:
    BLT.S LR9 {{ cr.cols }} column ;;
    INC LR5 1 ; ADD LR6 LR6 {{ cr.block_stride }} ;;
    BLT.S LR5 {{ cr.blocks }} next_block ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; DEC LR5 1 ; SUB LR4 LR4 LR5 ;;
    BLT.S LR3 {{ cr.batch_end }} batch ;;
    HALT ;;
next_block:
    SUB LR4 LR4 LR7 ; INC LR4 1 ;;
    B block ;;
