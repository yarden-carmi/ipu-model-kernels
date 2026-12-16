# out[r*nb + b, lanes] = in1[b, lanes] * in0[r]   (col broadcast; in0 [1,1,R] = one row of 128 lanes holding R scalars,
# in1 [1,1,N] = nb = N/128 rows, out [1,1,R,N] = R*nb rows in row order r, b).
# A word reads an LR after its own LR writes: the load and the store see their pointer after the word's ADD/INC.
# So LR1 = b at a trip's start and the multiply word loads row b+1 (one ahead) into slot 0; LR2 starts at -1 (DEC).
# The group's tail resets LR1 to 0 and loads row 0 for the next group.
# LR0 = 0 slot, LR1 = in1 row pointer, LR2 = out row, LR3 = r (scalar lane of R0), LR4 = inner counter, LR15 = 0.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 {{ cr.lastb }} ;;
    DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
inner:
    MULT.RC.VE LR0 LR3 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; ADD LR1 LR1 {{ cr.one }} ; INC LR2 1 ; DEC LR4 1 ; BNE LR4 CR0 inner ;;
    SUB LR1 LR1 {{ cr.nb }} ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; SET LR4 {{ cr.lastb }} ; INC LR3 1 ; BNE LR3 {{ cr.lastg }} inner ;;
    HALT ;;
