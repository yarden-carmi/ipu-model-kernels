// Gather the patch view by its flattened storage offset.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR15 {{ cr.out0_d1 }} ; SET LR12 LR14 ;;
row:
    SET LR4 LR12 ; SET LR11 {{ cr.out0_d2 }} ;;
    // Divide the flat offset by the stored row width, then by the packed row group.
    SET LR5 LR4 ; SET LR6 CR0 ;;
div_width:
    SET LR10 CR0 ;;
    INC LR10 {{ in0_d3 }} ;;
    BLT.S LR5 LR10 width_done ;;
    DEC LR5 {{ in0_d3 }} ; INC LR6 1 ; B div_width ;;
width_done:
    SET LR7 CR0 ;;
div_pack:
    SET LR10 CR0 ;;
    INC LR10 9 ;;
    BLT.S LR6 LR10 pack_done ;;
    DEC LR6 9 ; INC LR7 1 ; B div_pack ;;
pack_done:
    // packed word = group*run + slot*width + column
    SET LR8 CR0 ;;
group_mul:
    BEQ LR7 CR0 group_done ;;
    ADD LR8 LR8 {{ cr.group_rows }} ; DEC LR7 1 ; B group_mul ;;
group_done:
    BEQ LR6 CR0 slot_done ;;
    INC LR5 {{ in0_d3 }} ; DEC LR6 1 ; B group_done ;;
slot_done:
    BLT.S LR5 LR13 chunk ;;
    DEC LR5 128 ; INC LR8 1 ; B slot_done ;;
chunk:
    SET LR2 CR0 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
element:
    LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR9 LR2 LR13 ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR8 LR8 {{ cr.plane_rows }} ; DEC LR11 1 ;;
    INC LR2 1 ; BEQ LR11 CR0 end_row ;;
    BLT.S LR2 LR13 element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B chunk ;;
end_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    // Skip padding rows in the 256-aligned output.
{% if ((out0_d2 + 127) // 128) % 2 %}
    INC LR1 1 ;;
{% endif %}
    INC LR12 {{ out0_d0 }} ; DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    INC LR14 1 ; SET LR10 CR0 ;;
    INC LR10 {{ out0_d0 }} ;;
    BLT.S LR14 LR10 batch ;;
    HALT ;;
