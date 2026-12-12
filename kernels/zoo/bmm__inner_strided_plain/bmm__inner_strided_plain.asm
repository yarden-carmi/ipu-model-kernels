{% if false %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
head_new:
    SET LR4 CR0 ;;
row_new:
    SET LR5 LR1 ; SET LR6 LR2 ; SET LR11 {{ cr.arows }} ;;
    SET LR7 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; ADD LR6 LR6 {{ cr.tiles }} ;;
chunk_new:
    SET LR8 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    INC LR8 126 ;;
loop_new:
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ADD LR6 LR6 {{ cr.tiles }} ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; DEC LR8 1 ; BNE LR8 CR1 loop_new ;;
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; DEC LR11 1 ; BEQ LR11 CR1 store_new ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR7 CR0 ;;
    DEC LR7 1 ; ADD LR6 LR6 {{ cr.tiles }} ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ADD LR6 LR6 {{ cr.tiles }} ; B chunk_new ;;
store_new:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR4 1 ; BLT.S LR4 {{ cr.m_last }} row_new ;;
    INC LR10 1 ; BEQ LR10 {{ cr.b_last }} last_head_new ;;
    BEQ LR14 CR0 upper_new ;;
    SET LR14 CR0 ; INC LR2 1 ; B head_new ;;
upper_new:
    INC LR14 64 ; B head_new ;;
last_head_new:
    HALT ;;
{% elif bpack == 2 and k % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ n }} ;;
head_fast:
    SET LR4 CR0 ;;
row_fast:
    SET LR5 LR1 ; SET LR6 LR2 ; SET LR11 {{ cr.arows }} ;;
    SET LR7 CR0 ; DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR7 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
pair_first:
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; SET LR8 CR0 ;;
    INC LR8 62 ;;
pair_loop:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ; DEC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; BNE LR8 CR1 pair_loop ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; DEC LR11 1 ; BEQ LR11 CR1 store_fast ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR7 CR0 ;;
    DEC LR7 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; B pair_first ;;
store_fast:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR4 1 ; BLT.S LR4 {{ cr.m_last }} row_fast ;;
    ADD LR2 LR2 {{ cr.bhead_new }} ; INC LR10 1 ; BLT.S LR10 {{ cr.b_last }} head_fast ;;
    HALT ;;
{% elif bpack == 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
head_p:
    SET LR4 CR0 ;;
row_p:
    SET LR5 LR1 ; SET LR6 LR2 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.k }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; DEC LR7 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; DEC LR8 1 ; BEQ LR8 CR1 store_p ;;
    SET LR9 CR0 ;;
    INC LR9 {{ n }} ;;
odd_p:
    MULT.RC.VE LR9 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; DEC LR8 1 ; BEQ LR8 CR1 store_p ;;
    INC LR6 1 ;;
    BNE LR7 {{ cr.full }} load_p ;;
    SET LR7 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR7 1 ;;
load_p:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 odd_p ;;
store_p:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.arows }} ; INC LR4 1 ; BLT.S LR4 {{ cr.m_last }} row_p ;;
    ADD LR2 LR2 {{ cr.bhead_new }} ; INC LR10 1 ; BLT.S LR10 {{ cr.b_last }} head_p ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    SET LR13 CR0 ;;
head:
    SET LR4 CR0 ; SET LR1 LR13 ;;
row:
    SET LR5 CR0 ;;
tile:
    SET LR6 LR2 ; SET LR7 LR14 ; SET LR8 LR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    ADD LR6 LR6 LR5 ; SET LR9 {{ cr.k }} ;;
{% if k > 1 and k <= 128 %}
    ADD LR12 LR14 {{ cr.bounds }}.H ; DEC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.tiles }} ; INC LR7 1 ;;
{% if k > 2 %}
fast_loop:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.tiles }} ; INC LR7 1 ; BLT.S LR7 LR12 fast_loop ;;
{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; B store ;;
{% else %}
    DEC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR6 LR6 {{ cr.tiles }} ; DEC LR9 1 ; INC LR7 1 ; BEQ LR9 CR1 store ;;
loop:
    BNE LR7 {{ cr.full }} load ;;
    SET LR7 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR7 1 ;;
load:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR6 LR6 {{ cr.tiles }} ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 loop ;;
{% endif %}
store:
    BEQ LR5 {{ cr.bounds }}.L last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.arows }} ; INC LR4 1 ; BLT.S LR4 {{ cr.m_last }} row ;;
    ADD LR2 LR2 {{ cr.bhead_new }} ; INC LR10 1 ; ADD LR14 LR14 {{ cr.k }} ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR14 LR12 head_next ;;
    DEC LR14 128 ; INC LR13 1 ; B head_test ;;
head_next:
    NOP ;;
head_test:
    BLT.S LR10 {{ cr.b }} head ;;
    HALT ;;
{% endif %}
