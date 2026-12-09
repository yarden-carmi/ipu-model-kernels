    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    ADD LR8 LR13 LR13 ;;
    SET LR6 LR13 ;;
    DEC LR6 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }}.L row ;;
    SUB LR5 LR5 {{ cr.span }}.L ; INC LR4 1 ; B origin ;;
row:
    SET LR7 LR5 ; SET LR12 {{ cr.outwidth }}.L ;;
    SET LR11 {{ cr.dims }}.H ; SET LR3 CR0 ;;
    SUB LR11 LR11 LR15 ;;
in1_divide:
    BLT.S LR11 LR13 in1_ready ;;
    DEC LR11 128 ; INC LR3 1 ; B in1_divide ;;
in1_ready:
    SET LR9 LR4 ; SET LR10 LR7 ;;
initial_index:
    BEQ LR9 CR0 initial_divide ;;
    ADD LR10 LR10 {{ cr.span }}.L ; DEC LR9 1 ; B initial_index ;;
initial_divide:
    SET LR9 LR10 ; SET LR10 CR0 ;;
initial_chunk:
    BLT.S LR9 LR13 preload ;;
    INC LR10 1 ; DEC LR9 128 ; B initial_chunk ;;
preload:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
gather:
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR10 LR10 {{ cr.linear_step }}.L ; DEC LR12 1 ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR3 LR3 {{ cr.wrap_step }}.L ; ADD LR9 LR9 {{ cr.linear_step }}.H ;;
    BLT.S LR9 LR13 normalized ;;
    DEC LR9 128 ; INC LR10 1 ;;
normalized:
    BNE LR2 LR6 advance ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
advance:
    BEQ LR12 CR0 end_row ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; B gather ;;
end_row:
    BEQ LR2 CR0 next_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
next_row:
    DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    SET LR10 {{ cr.outwidth }}.H ;;
pad:
    BEQ LR10 CR0 padded ;;
    ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR10 1 ; B pad ;;
padded:
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
