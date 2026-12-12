{% if false %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ;;
fast_head:
    SET LR4 {{ cr.m }} ;;
fast_row:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR5 {{ cr.tiles }} ; SET LR6 LR1 ;;
fast_tile:
    SET LR8 LR6 ; SET LR9 {{ cr.k }} ; SET LR10 LR11 ;;
    DEC LR10 1 ; DEC LR9 2 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR3 ;;
    ADD LR8 LR8 {{ cr.tiles }} ;;
    MULT.RC.VE LR3 LR10 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR3 ; INC LR10 1 ; ADD LR8 LR8 {{ cr.tiles }} ;;
fast_reduce:
    MULT.RC.VE LR3 LR10 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR3 ; INC LR10 1 ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR9 1 ; BNE LR9 CR1 fast_reduce ;;
    MULT.RC.VE LR3 LR10 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ;;
    BNE LR5 CR1 fast_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B fast_next ;;
fast_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
fast_next:
    INC LR2 1 ; INC LR6 1 ; DEC LR5 1 ; BNE LR5 CR1 fast_tile ;;
    ADD LR0 LR0 {{ cr.arows }} ; DEC LR4 1 ; BNE LR4 CR1 fast_row ;;
    ADD LR11 LR11 {{ cr.k }} ; SUB LR0 LR0 {{ cr.arows }} ;;
    BLT.S LR11 {{ cr.width }} fast_normalized ;;
    DEC LR11 128 ; INC LR0 1 ;;
fast_normalized:
    ADD LR1 LR1 {{ cr.headstride }} ; DEC LR15 1 ; BNE LR15 CR1 fast_head ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ;;
head:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.tiles }} ; SET LR6 LR1 ;;
tile:
    SET LR7 LR0 ; SET LR8 LR6 ; SET LR9 {{ cr.k }} ;;
    SET LR10 LR11 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR3 ;;
    DEC LR10 1 ;;
    MULT.RC.VE LR3 LR10 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; DEC LR9 1 ; ADD LR8 LR8 {{ cr.tiles }} ;;
    BEQ LR9 CR0 store ;;
reduce:
    BNE LR10 {{ cr.width }} load_b ;;
    SET LR10 CR0 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
load_b:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR3 ;;
    MULT.RC.VE LR3 LR10 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; DEC LR9 1 ; ADD LR8 LR8 {{ cr.tiles }} ; BNE LR9 CR1 reduce ;;
store:
    BNE LR5 CR1 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B next ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
next:
    INC LR2 1 ; INC LR6 1 ; DEC LR5 1 ; BNE LR5 CR1 tile ;;
    ADD LR0 LR0 {{ cr.arows }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR11 LR11 {{ cr.k }} ; SUB LR0 LR0 {{ cr.arows }} ;;
normalize:
    BLT.S LR11 {{ cr.width }} normalized ;;
    DEC LR11 128 ; INC LR0 1 ; B normalize ;;
normalized:
    ADD LR1 LR1 {{ cr.headstride }} ; DEC LR15 1 ; BNE LR15 CR1 head ;;
    HALT ;;
{% endif %}
