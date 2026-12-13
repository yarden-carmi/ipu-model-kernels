{# Scalar-gather each packed input row using two weight digits. #}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 LR14 ; SET LR12 CR0 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR2 LR6 ; SET LR9 {{ cr.kminus }} ;;
    SUB LR2 LR2 {{ cr.pitch }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
tap:
    ADD LR2 LR2 {{ cr.pitch }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BNE LR9 CR0 tap ;;
    BEQ LR11 CR1 final_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR11 1 ; B tile ;;
final_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.out0 }} LR0 ; SET LR13 LR12 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR13 ;;
    ADD LR13 LR13 {{ cr.seqstride }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR13 ;;
    SET LR10 CR0 ;;
    INC LR10 64 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ADD LR13 LR13 {{ cr.seqstride }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR13 ;;
    ADD LR13 LR13 {{ cr.seqstride }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR13 ; INC LR12 1 ;;
    INC LR7 1 ; DEC LR8 1 ; BEQ LR8 CR1 done ;;
    SET LR10 CR0 ;;
    INC LR10 64 ;;
    BLT.S LR7 LR10 row ;;
    SET LR7 CR0 ; INC LR6 1 ; B row ;;
done:
    HALT ;;
