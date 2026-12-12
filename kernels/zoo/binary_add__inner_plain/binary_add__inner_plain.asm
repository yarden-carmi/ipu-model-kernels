    # Transpose by collecting one scalar from each input row in the
    # corresponding output lane.  The operand has the same input layout.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ;;
width_loop:
    SET LR6 CR0 ; SET LR7 LR3 ;;
channel_loop:
    SET LR8 CR0 ;;
height_block:
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
element_loop:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; LD.MULT R1 LR7 {{ cr.operand }} ; INC LR9 1 ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; ADD LR7 LR7 LR13 ; INC LR8 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR9 LR14 element_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BLT.S LR8 LR10 height_block ;;
    INC LR6 1 ; BLT.S LR6 LR11 channel_loop ;;
    INC LR1 1 ; INC LR4 1 ; INC LR5 1 ;;
    {% if in0_d3 > 128 %}
    BGE.S LR1 LR12 done ;;
    BLT.S LR4 LR15 width_loop ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR3 1 ;;
    INC LR5 128 ;;
    {% endif %}
    BLT.S LR1 LR12 width_loop ;;
done:
    HALT ;;
