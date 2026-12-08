    SET LR0 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 {{ cr.groups }} ;;
    INC LR13 128 ; DEC LR11 1 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.heads }}.H ; SET LR4 {{ cr.heads }}.L ;;
head:
    SET LR5 {{ cr.n }} ; SET LR6 LR2 ; SET LR7 LR3 ;;
column:
    SET LR12 {{ cr.mchunks }} ;;
chunk:
    SET LR8 LR0 ; SET LR9 LR6 ; SET LR10 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VE LR14 LR7 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ; ADD LR8 LR8 {{ cr.mchunks }} ; ADD LR9 LR9 {{ cr.brows }} ;;
    BEQ LR10 CR0 write ;;
inner:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VE LR14 LR7 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; ADD LR8 LR8 {{ cr.mchunks }} ; ADD LR9 LR9 {{ cr.brows }} ; BGT.S LR10 CR1 inner ;;
write:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; INC LR0 1 ; DEC LR12 1 ; BGT.S LR12 CR1 chunk ;;
    SUB LR0 LR0 {{ cr.mchunks }} ; INC LR7 1 ; DEC LR5 1 ;;
    BLT.S LR7 LR13 column_check ;;
    SET LR7 CR0 ; INC LR6 1 ;;
column_check:
    BNE LR5 CR0 column ;;
    ADD LR0 LR0 {{ cr.head_a }} ; ADD LR3 LR3 {{ cr.n }} ; DEC LR4 1 ;;
normalize:
    BLT.S LR3 LR13 head_check ;;
    DEC LR3 128 ; INC LR2 1 ; B normalize ;;
head_check:
    BNE LR4 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_b }} ; DEC LR15 1 ; BGT.S LR15 CR1 group ;;
    HALT ;;
