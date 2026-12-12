    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR3 {{ cr.groups }} ; SET LR13 CR1 ;;
    INC LR13 1 ;;
group:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.n }} ; SET LR11 LR1 ;;
column:
    SET LR6 {{ cr.chunks }} ; SET LR12 CR0 ;;
tile:
    ADD LR7 LR0 LR12 ; ADD LR8 LR11 LR12 ; SET LR9 {{ cr.k }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ;;
    ADD LR7 LR7 {{ cr.chunks }} ; ADD LR8 LR8 {{ cr.bstep }} ;;
    BEQ LR9 CR1 single ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ; DEC LR9 1 ;;
    BEQ LR9 CR1 last ;;
reduce:
    LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.bstep }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ; ADD LR7 LR7 {{ cr.chunks }} ; DEC LR9 1 ; BGT.S LR9 LR13 reduce ;;
last:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    BEQ LR6 CR1 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B next_tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
next_tile:
    INC LR2 1 ; INC LR12 1 ; DEC LR6 1 ; BGT.S LR6 CR1 tile ;;
    ADD LR11 LR11 {{ cr.chunks }} ; DEC LR5 1 ; BGT.S LR5 CR1 column ;;
    ADD LR0 LR0 {{ cr.astep }} ; DEC LR4 1 ; BGT.S LR4 CR1 row ;;
    ADD LR1 LR1 {{ cr.bgroup }} ; DEC LR3 1 ; BGT.S LR3 CR1 group ;;
    HALT ;;
