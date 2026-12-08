{# Both operands have K on lanes; aggregate each dot into its output lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
column:
    SET LR7 LR1 ; SET LR8 LR4 ; SET LR9 {{ cr.arows }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.L ; INC LR7 1 ; INC LR8 1 ; DEC LR9 1 ;;
    BEQ LR9 CR0 dot_done ;;
dot:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dsfull }}.L ; INC LR7 1 ; INC LR8 1 ; DEC LR9 1 ; BGT.S LR9 CR1 dot ;;
dot_done:
    INC LR5 1 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.brows }} ;;
    BEQ LR6 {{ cr.n }} last ;;
    BLT.S LR5 LR10 column ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR5 CR0 ; B column ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.m }} row ;;
    HALT ;;
