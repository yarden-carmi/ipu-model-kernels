// Walk the transposed view in logical order; in0's packed layout is flat
// in its lane dimension across the packed innermost dimension.
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; INC LR13 128 ;;
column:
    // LR14:LR15 holds quotient and remainder of column*d1 / d2.
    SET LR4 LR14 ; SET LR5 LR15 ; SET LR6 CR0 ;;
    SET LR7 LR15 ;;
multiply:
    BEQ LR7 CR0 address ;;
    ADD LR6 LR6 {{ cr.d1 }} ; DEC LR7 1 ; B multiply ;;
address:
    ADD LR6 LR6 LR4 ; SET LR8 CR0 ;;
divide:
    BLT.S LR6 LR13 begin ;;
    DEC LR6 128 ; INC LR8 1 ; B divide ;;
begin:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 LR13 ;;
    DEC LR10 1 ; DEC LR11 1 ;;
chunk:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
gather:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.scalar }}.H ; INC LR9 1 ; INC LR10 1 ;;
    // Next logical element increments the packed physical address by d1,
    // except at a stored innermost-dimension wrap.
    INC LR5 1 ; ADD LR6 LR6 {{ cr.step_lane }} ; ADD LR8 LR8 {{ cr.step_row }} ;;
    BLT.S LR6 LR13 no_carry ;;
    DEC LR6 128 ; INC LR8 1 ;;
no_carry:
    BLT.S LR5 {{ cr.d2 }} no_wrap ;;
    SET LR5 CR0 ; SUB LR8 LR8 {{ cr.plane_rows }} ; INC LR6 1 ;;
    BLT.S LR6 LR13 no_wrap ;;
    DEC LR6 128 ; INC LR8 1 ;;
no_wrap:
    BEQ LR9 {{ cr.d1 }} finish_chunk ;;
    BEQ LR10 LR11 full_chunk ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; B gather ;;
full_chunk:
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR10 CR0 ;;
    DEC LR10 1 ; B chunk ;;
finish_chunk:
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    // Advance starting logical offset by d1 for the next column.
    ADD LR15 LR15 {{ cr.d1 }} ;;
normalize:
    BLT.S LR15 {{ cr.d2 }} next_column ;;
    SUB LR15 LR15 {{ cr.d2 }} ; INC LR14 1 ; B normalize ;;
next_column:
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.columns }} column ;;
    HALT ;;
