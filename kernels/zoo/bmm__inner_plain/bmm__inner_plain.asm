    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    INC LR10 64 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
    SET LR12 {{ cr.bhead }} ; SET LR13 CR0 ;;
    SET LR14 {{ cr.b }} ;;
copy_head:
    SET LR15 CR0 ;;
copy_row:
    LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in1 }}.L {{ cr.tmp }} LR13 ;;
    INC LR13 1 ; INC LR15 1 ;;
    BLT.S LR15 LR12 copy_row ;;
    DEC LR14 1 ; BNE LR14 CR1 copy_head ;;
head:
    SET LR5 CR0 ;;
pair:
    SET LR6 LR2 ; SET LR7 CR0 ; SET LR14 {{ cr.k }} ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 CR0 ; ADD LR12 LR1 {{ cr.arows }} ;;
    LD.MULT R1 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ;;
    BNE LR7 CR0 inner ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 LR11 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; INC LR6 1 ; DEC LR14 1 ; BEQ LR14 CR1 finish_pair ;;
    B load_next ;;
inner:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR12 LR8 LR11 ;;
    MULT.RC.VE LR10 LR12 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; INC LR6 1 ; DEC LR14 1 ; BEQ LR14 CR1 finish_pair ;;
load_next:
    BLT.S LR8 LR11 load_b ;;
    INC LR1 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.arows }} chunk ;;
finish_pair:
    INC LR1 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR5 2 ;;
    BLT.S LR5 {{ cr.m }} pair ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.b }} head ;;
    HALT ;;
load_b:
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ; B inner ;;
