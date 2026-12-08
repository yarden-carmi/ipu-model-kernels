{# Dot products directly from the handed feature-major rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR9 LR3 ; SET LR8 LR10 ; SET LR11 CR0 ;;
pack:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR11 ; ADD LR9 LR9 LR12 ; DEC LR8 1 ;;
    INC LR11 1 ; BNE LR8 CR0 pack ;;
    SET LR7 LR1 ; SET LR8 {{ cr.m }} ; SET LR11 CR0 ;;
row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR9 CR0 ; SET LR15 LR10 ;;
dot:
    LD.MULT R0 LR9 {{ cr.packed }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.dotds }}.L ; INC LR9 1 ; DEC LR15 1 ;;
    INC.MODP2 LR11 CR1 7 ; BEQ LR15 CR0 last ;;
    BNE LR11 CR0 dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR11 CR0 ; B dot ;;
last:
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR15 LR10 last_wide ;;
    BEQ LR11 {{ cr.dsfull }}.H last_packed_store ;;
    BNE LR8 CR1 next_row ;;
last_packed_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR11 CR0 ; B next_row ;;
last_wide:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR11 CR0 ;;
next_row:
    ADD LR7 LR7 {{ cr.arows }} ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR2 LR2 {{ cr.k }} ; INC LR6 1 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR2 LR15 normalized ;;
    DEC LR2 128 ; INC LR1 1 ; INC LR3 1 ;;
normalized:
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; B head ;;
done:
    HALT ;;
