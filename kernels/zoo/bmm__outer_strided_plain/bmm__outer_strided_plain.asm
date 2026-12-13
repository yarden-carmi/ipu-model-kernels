{# Each vector of queries is multiplied by one scalar key at a time. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 128 ; DEC LR3 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR1 LR6 ; ADD LR8 LR2 LR5 ; SET LR9 {{ cr.k }} ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR9 1 ;;
    ADD LR7 LR7 {{ cr.arows }} ; BEQ LR9 CR0 single ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR9 1 ;;
reduce:
    LD.MULT R0 LR8 {{ cr.in1 }} ; ADD LR7 LR7 {{ cr.arows }} ; BEQ LR9 CR0 last ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR9 1 ; B reduce ;;
last:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.arows }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR4 1 ;;
    BLT.S LR4 LR10 next_column ;;
    SET LR4 CR0 ; INC LR5 1 ;;
next_column:
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.n }} column ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B tile ;;
