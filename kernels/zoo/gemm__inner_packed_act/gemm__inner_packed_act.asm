{# Traverse columns, accumulating each output height coordinate in its lane. #}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR3 1 ;;
channel:
    SET LR14 CR0 ;;
column:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR15 LR14 ;;
pixel:
    SET LR8 LR12 ; SET LR5 LR2 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; INC LR8 1 ;;
dot:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR6 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.k_last }} dot ;;
    INC LR7 1 ; INC LR10 1 ; ADD LR15 LR15 LR1 ;;
    BLT.S LR15 {{ cr.group }} no_wrap ;;
    SET LR15 LR14 ; INC LR2 1 ;;
no_wrap:
    BEQ LR10 {{ cr.height }} last_row ;;
    BLT.S LR7 LR9 pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 CR0 ; B pixel ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR14 1 ;;
    BLT.S LR14 LR1 column ;;
    ADD LR12 LR12 {{ cr.k }} ; INC LR11 1 ;;
    ADD LR12 LR12 {{ cr.k }} ;;
    INC LR12 2 ; BLT.S LR11 {{ cr.n }} channel ;;
    HALT ;;
