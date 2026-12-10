    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ; SET LR13 CR0 ;;
    SET LR14 CR1 ;;
    {% for i in range(7) %}
    ADD LR14 LR14 LR14 ;;
    {% endfor %}
batch:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
channel:
    LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR2 LR12 LR9 ; SET LR11 CR0 ;;
    SET LR4 CR0 ; SET LR5 LR8 ;;
    {% for i in range(24) %}
    ADD LR5 LR5 LR5 ;;
    {% endfor %}
row:
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if in0_d3 <= 32 %}
    {% for x in range(in0_d3) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.blocks }} ;;
    ADDBI LRD6 1 ;;
    {% endfor %}
    {% else %}
pixel:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.blocks }} ;;
    ADDBI LRD6 1 ; BLT.S LR3 {{ cr.width }} pixel ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.height }} row ;;
    INC LR8 1 ; INC LR10 1 ;;
    BLT.S LR8 LR14 same_block ;;
    SET LR8 CR0 ; INC LR9 1 ;;
same_block:
    BLT.S LR10 {{ cr.channels }} channel ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
