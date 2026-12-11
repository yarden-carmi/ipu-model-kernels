{% set p = [1, 128 // in0_d1]|max %}
    DEC LR2 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 {{ p }} ; INC LR14 127 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
channel:
    ADD LR1 LR9 LR10 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR11 LR4 ; SET LR12 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
pixel:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; INC LR6 1 ;;
    BEQ LR6 {{ cr.plane_pixels }} final ;;
{% if p > 1 %}
    INC LR12 1 ; INC LR11 {{ in0_d1 }} ;;
    BNE LR12 LR13 no_slot_reset ;;
    SET LR12 CR0 ; SET LR11 LR4 ; ADD LR1 LR1 {{ cr.pixel_stride }} ;;
no_slot_reset:
{% else %}
    ADD LR1 LR1 {{ cr.pixel_stride }} ;;
{% endif %}
    BEQ LR7 {{ cr.width_last }} width_reset ;;
    INC LR7 1 ;;
    B row_check ;;
width_reset:
    SET LR7 CR0 ;;
{% if p > 1 %}
    BEQ LR12 CR0 row_check ;;
    SET LR12 CR0 ; SET LR11 LR4 ; ADD LR1 LR1 {{ cr.pixel_stride }} ;;
{% endif %}
row_check:
    BNE LR5 LR14 pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    B pixel ;;
final:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    INC LR3 1 ; INC LR4 1 ;;
    BNE LR4 {{ cr.lane_count }} nowrap ;;
    SET LR4 CR0 ; INC LR10 1 ;;
nowrap:
    BLT.S LR3 {{ cr.channels }} channel ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batch_end }} batch ;;
    HALT ;;
