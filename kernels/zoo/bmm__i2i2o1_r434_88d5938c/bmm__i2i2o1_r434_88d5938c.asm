    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
group:
    SET LR4 {{ cr.mds }}.L ; SET LR9 CR0 ;;
row:
    SET LR5 {{ cr.n }} ; SET LR15 CR0 ;;
column:
    SET LR13 LR0 ; SET LR14 LR1 ; SET LR12 CR0 ;;
    SET LR10 LR15 ;;
head:
    SET LR6 LR13 ; SET LR7 LR14 ; SET LR8 {{ cr.k }} ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR11 ;;
    MULT.RC.VE LR10 LR9 0 LR11 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.ds }}.H ; ADD LR6 LR6 {{ cr.strides }}.H ; ADD LR7 LR7 {{ cr.strides }}.L ; DEC LR8 1 ; BEQ LR8 CR1 head_end ;;
key:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR11 ;;
    MULT.RC.VE LR10 LR9 0 LR11 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.ds }}.H ; ADD LR6 LR6 {{ cr.strides }}.H ; ADD LR7 LR7 {{ cr.strides }}.L ; DEC LR8 1 ; BGT.S LR8 CR1 key ;;
head_end:
    ADD LR13 LR13 {{ cr.astride }} ; ADD LR10 LR10 {{ cr.n }} ; INC LR12 1 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR10 LR8 no_wrap_head ;;
    SUB LR10 LR10 LR8 ; INC LR14 1 ;;
no_wrap_head:
    BLT.S LR12 {{ cr.heads }} head ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR15 1 ; DEC LR5 1 ;;
    BGT.S LR5 CR0 column ;;
    INC LR9 1 ; DEC LR4 1 ;;
    BLT.S LR9 LR8 no_wrap_row ;;
    SET LR9 CR0 ; INC LR0 1 ;;
no_wrap_row:
    BGT.S LR4 CR0 row ;;
    ADD LR0 LR0 {{ cr.groupa }} ; ADD LR1 LR1 {{ cr.groupb }} ; DEC LR3 1 ; BGT.S LR3 CR1 group ;;
    HALT ;;
