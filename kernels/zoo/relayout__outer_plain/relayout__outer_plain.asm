    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    {% for i in range(0, (in0_d0 * 64 + 127) // 128, 255) %}
    INC LR13 {{ [255, (in0_d0 * 64 + 127) // 128 - i] | min }} ;;
    {% endfor %}
    SET LR11 CR0 ;; INC LR11 64 ;;
width:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
group:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
channel:
    {% if in0_d0 != 1 %}SET LR9 CR0 ;{% endif %} SET LR10 LR2 ;;
    ADD LR10 LR10 LR5 ;;
batch:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.scalar }}.L {% if in0_d0 != 1 %}; ADD LR10 LR10 {{ cr.input_batch }} ; INC LR9 1{% endif %} ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.full }} no_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR8 CR0 ; INC LR12 1 ;;
no_store:
    {% if in0_d0 != 1 %}BLT.S LR9 {{ cr.batches_limit }} batch ;;{% endif %}
    INC LR4 1 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 {{ cr.full }} no_wrap ;;
    SET LR6 CR0 ; INC LR5 1 ;;
no_wrap:
    BLT.S LR4 {{ cr.channels_limit }} more_channels ;;
    B group_end ;;
more_channels:
    BLT.S LR7 LR11 channel ;;
group_end:
    BEQ LR8 CR0 group_stored ;;
    BLT.S LR4 {{ cr.channels_limit }} regular_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR12 1 ; B group_stored ;;
regular_store:
    ACTIVATE.QUANTIZE identity {{ cr.regular_empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR12 1 ;;
group_stored:
    BLT.S LR12 LR13 zero_row ;;
    B group_padded ;;
zero_row:
    MULT.EE LR0 CR0 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.regular_empty }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR12 1 ;;
    BLT.S LR12 LR13 zero_row ;;
group_padded:
    BLT.S LR4 {{ cr.channels_limit }} group ;;
    ADD LR2 LR2 {{ cr.src_stride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.widths }} width ;;
    HALT ;;
