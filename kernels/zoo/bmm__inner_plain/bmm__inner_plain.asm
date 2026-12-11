{# Stream each RHS row against the scalar in the current query row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.b }} ; SET LR13 CR0 ;;
    INC LR13 128 ; DEC LR3 1 ; SET LR15 {{ cr.tiles }} ;;
    DEC LR15 1 ; SET LR14 CR1 ;;
    INC LR14 1 ;;
head:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 CR0 ;;
tile:
    SET LR8 LR1 ; ADD LR7 LR2 LR6 ; SET LR9 {{ cr.k }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    SET LR11 LR9 ; BLE.S LR9 LR13 chunk_ready ;;
    SET LR11 LR13 ;;
chunk_ready:
    SUB LR9 LR9 LR11 ; SET LR10 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR10 1 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; BLE.S LR11 CR1 last ;;
dot:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR10 1 ; ADD LR7 LR7 {{ cr.tiles }} ; DEC LR11 1 ; BGT.S LR11 LR14 dot ;;
last:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; BEQ LR9 CR0 store ;;
    INC LR8 1 ; ADD LR7 LR7 {{ cr.tiles }} ; B chunk ;;
store:
    INC LR6 1 ; BLT.S LR6 LR15 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.arows }} ; DEC LR5 1 ; BGT.S LR5 CR1 row ;;
    ADD LR2 LR2 {{ cr.headstep }} ; DEC LR4 1 ; BGT.S LR4 CR1 head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B tile ;;
