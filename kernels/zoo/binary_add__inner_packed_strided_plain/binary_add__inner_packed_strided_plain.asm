    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    SET LR6 LR13 ;;
    DEC LR6 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }}.L row ;;
    SUB LR5 LR5 {{ cr.span }}.L ; INC LR4 1 ; B origin ;;
row:
    SET LR12 {{ cr.outwidth }}.L ; SET LR9 LR4 ; SET LR10 LR5 ;;
    SET LR8 {{ cr.dims }}.H ; SET LR7 CR0 ;;
    SUB LR8 LR8 LR15 ;;
in1_divide:
    BLT.S LR8 LR13 in1_ready ;;
    DEC LR8 128 ; INC LR7 1 ; B in1_divide ;;
in1_ready:
    INC LR8 128 ;;
initial_index:
    BEQ LR9 CR0 initial_divide ;;
    ADD LR10 LR10 {{ cr.span }}.L ; DEC LR9 1 ; B initial_index ;;
initial_divide:
    SET LR9 LR10 ; SET LR10 CR0 ;;
initial_chunk:
    BLT.S LR9 LR13 chunk ;;
    INC LR10 1 ; DEC LR9 128 ; B initial_chunk ;;
chunk:
    SET LR2 CR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
fast_gather:
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR7 {{ cr.in1 }} ; ADD LR10 LR10 {{ cr.linear_step }}.L ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR7 LR7 {{ cr.scalar }}.H ; BLT.S LR9 {{ cr.wrap_step }}.L fast_no_wrap ;;
    DEC LR9 {{ 128 - (out0_d0 * out0_d1) % 128 }} ; INC LR10 1 ; INC LR2 1 ;;
    BLT.S LR2 LR13 fast_load ;;
    B fast_done ;;
fast_no_wrap:
    ADD LR9 LR9 {{ cr.linear_step }}.H ; INC LR2 1 ;;
    BGE.S LR2 LR13 fast_done ;;
fast_load:
    LD.MULT R0 LR10 {{ cr.in0 }} ; B fast_gather ;;
fast_done:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; DEC LR12 128 ;;
    BNE LR12 CR0 chunk ;;
    DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
