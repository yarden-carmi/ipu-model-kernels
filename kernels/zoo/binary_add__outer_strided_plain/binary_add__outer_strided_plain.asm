{# Walk each patches pixel and its channels, filling packed output rows. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    SET LR4 {{ cr.full_count }} ; DEC LR5 1 ; SET LR14 {{ cr.full_count }} ;;
    DEC LR14 1 ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ;;
batch:
    SET LR11 CR0 ; SET LR9 CR0 ;;
    {# The batch selects the corresponding flattened spatial position. #}
    SET LR11 LR10 ;;
pixel:
    SET LR1 LR11 ; SET LR6 CR0 ; SET LR3 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
channel:
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; INC LR3 1 ; INC LR6 1 ;;
    INC LR4 1 ; INC LR7 1 ; BEQ LR7 LR14 store_row ;;
after_store:
    BEQ LR6 {{ cr.channels }} end_pixel ;;
    BLT.S LR3 {{ cr.full_count }} channel ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B channel ;;
store_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR7 CR0 ;;
    SET LR4 {{ cr.full_count }} ; INC LR2 1 ; LD.MULT R1 LR2 {{ cr.in1 }} ; B after_store ;;
end_pixel:
    ADD LR11 LR11 {{ cr.pixel_group }} ; INC LR9 1 ; BLT.S LR9 {{ cr.pixels }} pixel ;;
    ADD LR10 LR10 {{ cr.src_stride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batches }} batch ;;
{% if (out0_d0 * out0_d1 * out0_d2) % 128 %}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endif %}
    HALT ;;
