// out row k = 3*d1 + c holds out[d1, 128c + l] for lane l.
// in0 is flat storage: element (d1, d2) is flat e = d1 + 1500*d2 = 128*R + Q, so
// out[d1, 128c+l] = in0 row R, lane Q with (R, Q) = (1500c + d1>>7 + 11l + carries, ...).
// Each output lane is gathered as x_l * e_l (e_l = identity row l, fold()), accumulated over l.
    SET LR13 CR14 ;;
    SET LR12 CR0 ;;
    INC LR12 1 ;;
    INC LR12 1 ;;
    INC LR12 1 ;;
    SET LR3 LR12 ;;
row:
    LD.MULT.CYCLIC LR1 CR3 LR13 ;;
    SET LR7 LR4 ; SET LR8 LR5 ;;
    SET LR9 CR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 CR15.L CR5.L ; ACC.ADD.FIRST ;;
lloop:
    LD.MULT R0 LR7 CR2 ;;
    LD.MULT.CYCLIC LR9 CR10 LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR15.L CR5.L ; ACC.ADD ;;
    ADD LR8 LR8 CR12 ; ADD LR7 LR7 CR13 ; INC LR9 1 ;;
    BLT.S LR8 CR14 l_nc ;;
    SUB LR8 LR8 CR14 ; INC LR7 1 ;;
l_nc:
    BNE LR9 CR14 lloop ;;
    MULT.RC.VE LR13 CR1 0 LR0 CR15.L CR6.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity CR15.L CR7.L CR4 LR1 ;;
    INC LR1 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 same ;;
    SET LR3 LR12 ; INC LR2 1 ; INC LR5 1 ;;
    BLT.S LR5 CR14 g_nc ;;
    SUB LR5 LR5 CR14 ; INC LR6 1 ;;
g_nc:
    SET LR4 LR6 ;;
    BNE LR2 CR11 row ;;
    B pad ;;
same:
    ADD LR4 LR4 CR11 ;;
    B row ;;
pad:
    BNE LR1 CR8 pad_do ;;
    HALT ;;
pad_do:
    ACTIVATE.QUANTIZE identity CR9.L CR7.L CR4 LR1 ;;
    INC LR1 1 ;;
    B pad ;;
