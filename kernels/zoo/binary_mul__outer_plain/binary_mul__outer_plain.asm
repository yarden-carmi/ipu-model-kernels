    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR7 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
{% if in0_d2 % 2 == 0 and in0_d3 >= 2 and in0_d3 <= 64 %}
    DEC LR6 1 ;;
{% endif %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
block:
    LD.MULT R0 LR8 {{ cr.in1 }} ; SET LR11 CR0 ;;
channel:
    SET LR5 LR8 ; SET LR9 CR0 ;;
    SUB LR5 LR5 {{ cr.blocks }} ;;
group:
{% if in0_d2 % 2 == 0 and in0_d3 >= 2 and in0_d3 <= 64 %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR12 {{ cr.group_pixels }} ; INC LR9 1 ;;
    DEC LR12 2 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR5 LR5 {{ cr.blocks }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR5 LR5 {{ cr.blocks }} ; INC LR10 1 ;;
pixel_even:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR5 LR5 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR10 1 ; BLT.S LR10 LR12 pixel_even ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; BLT.S LR9 {{ cr.groups }} group ;;
    ADDBI LRD0 1 ; INC LR7 1 ;;
    INC LR11 1 ; BEQ LR7 {{ cr.channels }} end ;;
    BLT.S LR11 LR15 channel ;;
    SET LR0 CR0 ; SET LR1 CR0 ; INC LR8 1 ; BEQ CR0 CR0 block ;;
{% else %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR12 {{ cr.group_pixels }} ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.groups }} pixel_setup ;;
    SET LR12 {{ cr.last_pixels }} ; SET LR13 {{ cr.last_ds }} ;;
pixel_setup:
    DEC LR12 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR5 LR5 {{ cr.blocks }} ; DEC LR12 1 ; BEQ LR12 CR0 single ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR5 LR5 {{ cr.blocks }} ; INC LR10 1 ; BEQ LR12 CR0 last_pixel ;;
pixel:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR5 LR5 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR10 1 ; BLT.S LR10 LR12 pixel ;;
last_pixel:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ;;
    BEQ LR9 {{ cr.groups }} last_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; BEQ CR0 CR0 group ;;
single:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    BEQ LR9 {{ cr.groups }} last_store ;;
last_store:
    ACTIVATE.QUANTIZE identity {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; ADDBI LRD0 1 ; INC LR7 1 ;;
    INC LR11 1 ; BEQ LR7 {{ cr.channels }} end ;;
    BLT.S LR11 LR15 channel ;;
    SET LR0 CR0 ; SET LR1 CR0 ; INC LR8 1 ; BEQ CR0 CR0 block ;;
{% endif %}
end:
    HALT ;;
