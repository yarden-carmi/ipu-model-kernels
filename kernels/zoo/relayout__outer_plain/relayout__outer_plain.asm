    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR11 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR12 LR2 ; SET LR6 CR0 ;;
channel:
    SET LR3 LR12 ; SET LR13 CR0 ;;
height:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if in0_d3 <= 32 %}
    {% for i in range(in0_d3) %}
    LD.MULT R0 LR3 {{ cr.in0 }} {% if not loop.first %}; ADDBI LRD8 1{% endif %} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    {% endfor %}
    {% else %}
pixel:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR14 1 ;;
    ADDBI LRD8 1 ; BLT.S LR14 {{ cr.width }} pixel ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.height }} height ;;
    INC LR10 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.full }} no_wrap ;;
    SET LR6 CR0 ; INC LR12 1 ;;
no_wrap:
    BLT.S LR10 {{ cr.channels_limit }} channel ;;
    ADD LR2 LR2 {{ cr.batch_input }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches_limit }} batch ;;
    HALT ;;
