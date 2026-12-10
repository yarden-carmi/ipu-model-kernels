{# Gather a packed output row from the input's independent channel rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; DEC LR1 1 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
width:
    SET LR9 LR12 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR3 LR9 ; SET LR10 CR0 ;;
batch:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR10 1 ; INC LR8 1 ; ADD LR3 LR3 {{ cr.batch_step }} ;;
    ADDBI LRD6 1 ; BLT.S LR8 LR2 keep_row ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
keep_row:
    BLT.S LR10 {{ cr.in0_d0 }} batch ;;
    ADD LR9 LR9 {{ cr.channel_stride }} ; INC LR11 1 ; INC LR15 1 ;;
    BLT.S LR11 {{ cr.in0_d1 }} more_channel ;;
    BEQ LR8 CR0 pad_end ;;
    ACTIVATE.QUANTIZE identity {{ cr.end_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    BEQ CR0 CR0 pad_end ;;
more_channel:
    BLT.S LR15 {{ cr.pack_width }} channel ;;
    SET LR15 CR0 ;;
    BEQ LR8 CR0 channel ;;
    ACTIVATE.QUANTIZE identity {{ cr.group_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    BEQ CR0 CR0 channel ;;
pad_end:
{% set extra = (in0_d0 * 64 + 127) // 128 - (in0_d0 * ((in0_d1 - 1) % 64 + 1) + 127) // 128 %}
{% if extra > 0 %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR10 CR0 ; SET LR3 CR0 ;;
    INC LR3 {{ extra }} ;;
pad_loop:
    ACTIVATE.QUANTIZE identity {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR10 1 ;;
    BLT.S LR10 LR3 pad_loop ;;
{% endif %}
    INC LR13 1 ; INC LR14 1 ; ADDBI LRD4 1 ;;
    BLT.S LR13 {{ cr.in0_d2 }} width_next ;;
    HALT ;;
width_next:
    BLT.S LR14 LR2 width ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR12 1 ;;
    BEQ CR0 CR0 width ;;
