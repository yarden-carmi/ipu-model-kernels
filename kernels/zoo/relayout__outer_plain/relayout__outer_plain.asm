    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ;;
height:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 LR2 ;;
channel:
    {% if in0_d3 <= 32 %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 LR7 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {% for i in range(in0_d3) %}
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD8 7 {% if not loop.first %}; ADDBI LRD8 1{% endif %} {% if not loop.last %}; LD.MULT R0 LR11 {{ cr.in0 }} ; ADD LR11 LR11 {{ cr.channel_chunks }}{% endif %} ;;
    {% endfor %}
    {% else %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 LR7 ;;
width:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD8 7 ; ADD LR11 LR11 {{ cr.channel_chunks }} ;;
    ADDBI LRD8 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.width }} width ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ; INC LR6 1 ;;
    {% if in0_d1 > 128 %}
    BLT.S LR6 {{ cr.full }} nowrap ;;
    SET LR6 CR0 ; INC LR7 1 ;;
nowrap:
    {% endif %}
    BLT.S LR5 {{ cr.channels }} channel ;;
    ADD LR2 LR2 {{ cr.row_step }} ; INC LR4 1 ; BLT.S LR4 {{ cr.height }} height ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
