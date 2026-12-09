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
    SET LR7 LR5 ; SET LR12 {{ cr.out0_d2 }} ;;
    SET LR9 LR7 ; SET LR10 LR4 ;;
initial_index:
    BEQ LR9 CR0 initial_divide ;;
    ADD LR10 LR10 {{ cr.scalar }}.H ; DEC LR9 1 ; B initial_index ;;
initial_divide:
    SET LR9 LR10 ; SET LR10 CR0 ;;
initial_chunk:
    BLT.S LR9 LR13 chunk ;;
    INC LR10 1 ; DEC LR9 128 ; B initial_chunk ;;
chunk:
    LD.MULT R1 LR3 {{ cr.in1 }} ; SET LR11 LR13 ;;
    INC LR3 1 ;;
gather:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; ADD LR10 LR10 {{ cr.linear_step }}.L ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; DEC LR12 1 ;;
    ADD LR9 LR9 {{ cr.linear_step }}.H ;;
    BLT.S LR9 LR13 normalized ;;
    DEC LR9 128 ; INC LR10 1 ;;
normalized:
    ADD LR7 LR7 {{ cr.span }}.H ;;
    BLT.S LR7 {{ cr.span }}.L no_wrap ;;
    SUB LR7 LR7 {{ cr.span }}.L ; SUB LR10 LR10 {{ cr.wrap_step }}.L ;;
    BLT.S LR9 {{ cr.wrap_step }}.H borrow ;;
    B subtract_wrap ;;
borrow:
    INC LR9 128 ; DEC LR10 1 ;;
subtract_wrap:
    SUB LR9 LR9 {{ cr.wrap_step }}.H ;;
no_wrap:
    BNE LR2 LR6 advance ; INC LR2 1 ; INC LR11 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
advance:
    BEQ LR12 CR0 end_row ;;
    BLT.S LR11 LR8 gather ;;
    B chunk ;;
end_row:
    BEQ LR2 CR0 next_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
next_row:
    DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    SET LR10 CR0 ;;
pad:
    BEQ LR10 CR0 padded ;;
    ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR10 1 ; B pad ;;
padded:
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
