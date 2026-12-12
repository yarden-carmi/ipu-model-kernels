    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ;;
head:
    SET LR4 CR0 ;;
row:
    SET LR5 CR0 ;;
tile:
    SET LR6 LR2 ; SET LR7 CR0 ; SET LR8 LR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    ADD LR6 LR6 LR5 ; SET LR9 {{ cr.k }} ;;
{% if k > 1 and k <= 128 %}
    DEC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.tiles }} ; INC LR7 1 ;;
{% if k > 2 %}
fast_loop:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.tiles }} ; INC LR7 1 ; BLT.S LR7 {{ cr.bounds }}.H fast_loop ;;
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
    ADD LR2 LR2 {{ cr.bhead_new }} ; INC LR10 1 ; BLT.S LR10 {{ cr.b_last }} head ;;
    HALT ;;
