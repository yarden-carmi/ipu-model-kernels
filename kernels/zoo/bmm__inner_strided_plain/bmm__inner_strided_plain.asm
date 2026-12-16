{# Dot products are reduced directly into the output lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR8 CR1 ;; INC LR14 128 ; INC LR8 1 ;;
row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ; SET LR10 CR0 ; SET LR11 {{ cr.cols }} ;;
tile:
    SET LR12 LR11 ; SET LR13 CR0 ; BLT.S LR11 LR14 ready ;;
    SET LR12 LR14 ;;
ready:
    LD.MULT R0 LR10 {{ cr.in1 }} ; DEC LR13 1 ; BEQ LR12 CR1 last_dot ;;
dot:
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dotds }}.L ; INC LR10 1 ; INC LR13 1 ; DEC LR12 1 ; LD.MULT R0 LR10 {{ cr.in1 }} ; BNE LR12 LR8 dot ;;
last_dot:
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dotds }}.L ; INC LR10 1 ; INC LR13 1 ;;
    BLT.S LR14 LR11 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; ADD LR0 LR0 {{ cr.astep }} ; INC LR1 1 ; BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; DEC LR11 128 ;;
    INC LR9 1 ; B tile ;;
