{# Gather the column-major neighbour into an output row, then add in0. #}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
row:
    SET LR1 LR9 ; SET LR7 CR0 ;;
chunk:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
    SET LR6 CR13 ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; BEQ LR7 {{ cr.chunks }} gather_setup ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
gather_setup:
    DEC LR6 1 ; BEQ LR6 CR1 gather_last ;;
    DEC LR6 1 ;;
gather:
    MULT.EE LR2 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_one }}.H ; ADD LR1 LR1 {{ cr.groups }} ; INC LR4 1 ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; BLT.S LR5 LR6 gather ;;
gather_last:
    MULT.EE LR2 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_one }}.H ; INC LR4 1 ; ADD LR1 LR1 {{ cr.groups }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BLT.S LR7 {{ cr.chunks }} more ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B end_chunk ;;
more:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B chunk ;;
end_chunk:
    INC LR8 1 ; INC.MODP2 LR2 CR1 6 ;;
    BNE LR2 CR0 next ;;
    INC LR9 1 ;;
next:
    BLT.S LR8 {{ cr.in0_d1 }} row ;;
    SET LR8 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.batch_rows }} row ;;
    HALT ;;
