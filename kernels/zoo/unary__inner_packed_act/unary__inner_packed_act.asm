    SET LR10 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    DEC LR12 1 ;;
batch:
    SET LR11 CR0 ; SET LR3 LR10 ;;
group:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
pixel:
    SET LR1 LR3 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d1 > 1 %}
channel:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD6 1 ; ADD LR1 LR1 {{ cr.groups }} ; INC LR8 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR8 {{ cr.channels }} channel ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; ADDBI LRD4 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.pixels }} pixel ;;
    INC LR3 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.group_limit }} group ;;
    ADD LR10 LR10 LR14 ; INC LR13 1 ; BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
