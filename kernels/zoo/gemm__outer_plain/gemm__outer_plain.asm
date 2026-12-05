{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    DEC LR5 1 ; SET LR8 {{ cr.in0_d0 }} ;;
batch:
    SET LR11 LR14 ; SET LR10 CR0 ; SET LR6 {{ cr.in0_d1 }} ;;
mrow:
    SET LR7 {{ cr.tiles }} ; SET LR3 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR7 1 ; DEC LR9 1 ;;
npass:
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; SET LR4 LR9 ; SET LR2 LR11 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR12 1 ;;
kloop:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR12 1 ; ADD LR2 LR2 {{ cr.pitch }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; BNE LR12 CR0 kloop ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    BEQ LR7 CR0 tailst ;;
    {{ store(cr.full) }} ; B pend ;;
tailst:
    {{ store(cr.tail) }} ; B mend ;;
pend:
    INC LR3 1 ; ADD LR9 LR9 {{ cr.k }} ; DEC LR7 1 ; B npass ;;
mend:
    INC LR10 1 ; DEC LR6 1 ;;
    BNE LR10 {{ cr.width }} nowrap ;;
    SET LR10 CR0 ; INC LR11 1 ;;
nowrap:
    BNE LR6 CR0 mrow ;;
    ADD LR14 LR14 {{ cr.batch_stride }} ; DEC LR8 1 ;;
    BNE LR8 CR0 batch ;;
    HALT ;;
