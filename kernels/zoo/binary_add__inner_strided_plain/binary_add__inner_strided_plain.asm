    {# Gather the two input rows directly into the transposed output row. #}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
channel:
    SET LR4 CR0 ;;
chunk:
    SET LR5 CR0 ; ADD LR3 LR11 LR4 ;;
column:
    SET LR6 LR1 ; SET LR7 LR2 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
pixel:
    MULT.EE LR5 CR1 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.scalar }}.L ; INC LR8 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.scalar }}.L ; ADD LR6 LR6 {{ cr.step }} ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR8 {{ cr.pixel_count }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR9 LR3 {{ cr.plane }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR3 {{ (out0_d2 + 127) // 128 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.width }} column ;;
    INC LR4 1 ; SET LR1 LR6 ; SET LR2 LR7 ; BLT.S LR4 {{ cr.chunks }} chunk ;;
    ADD LR11 LR11 {{ cr.plane }} ; INC LR10 1 ;;
    ADD LR11 LR11 {{ cr.plane }} ;;
    SET LR1 LR10 ; BLT.S LR10 {{ cr.channel_limit }} channel ;;
    HALT ;;
