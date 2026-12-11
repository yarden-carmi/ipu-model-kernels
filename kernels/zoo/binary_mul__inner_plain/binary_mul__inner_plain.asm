{# Gather each column into an output row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    SET LR14 CR0 ; SET LR13 CR0 ; DEC LR7 1 ;;
column:
    SET LR3 CR0 ; SET LR12 CR0 ;;
plane:
    SET LR4 CR0 ; SET LR15 CR0 ;;
chunk:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; ADDB LRD8 LR2 ;;
    ADD LR6 LR1 LR3 ;;
    ADD LR6 LR6 LR15 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
gather:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR6 LR6 {{ cr.ic }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR5 1 ;;
    ADDBI LRD10 1 ; BLT.S LR5 {{ cr.full }}.H gather ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADD LR6 LR14 LR4 ;;
    LD.MULT.CYCLIC LR6 {{ cr.bias }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_bias }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    INC LR4 1 ; ADD LR15 LR15 {{ cr.chunk_rows }} ;;
    BLT.S LR4 {{ cr.oc }} chunk ;;
    ADD LR3 LR3 {{ cr.plane_rows }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.planes }} plane ;;
    INC LR13 1 ; ADD LR14 LR14 {{ cr.oc }} ; INC.MODP2 LR2 CR1 7 ;;
    BNE LR2 CR0 next_column ;;
    INC LR1 1 ;;
next_column:
    BLT.S LR13 {{ cr.out0_d3 }} column ;;
    HALT ;;
