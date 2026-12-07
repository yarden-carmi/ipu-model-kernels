{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ;;
    DEC LR9 1 ;;
row:
    SET LR6 CR0 ; SET LR7 CR0 ;;
tile:
    SET LR4 LR7 ; SET LR2 LR1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR11 CR0 ;;
chunk:
{% if k % 128 == 0 %}
    SET LR3 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; ADD LR11 LR11 {{ cr.chunk }} ;;
    DEC LR3 1 ; SET LR13 CR0 ;;
    INC LR13 126 ;;
{% else %}
    SET LR3 CR0 ; SET LR5 {{ cr.chunk }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    DEC LR3 1 ;;
    ADD LR12 LR11 {{ cr.chunk }} ;;
    BLT.S LR12 {{ cr.k }} dot_setup ;;
    SET LR5 {{ cr.k }} ;;
    SUB LR5 LR5 LR11 ;;
dot_setup:
    SET LR13 LR5 ;;
    DEC LR13 2 ;;
{% endif %}
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR13 dot ;;
{% if k % 128 != 0 %}    ADD LR11 LR11 LR5 ;;{% endif %}
    BLT.S LR11 {{ cr.k }} next_chunk ;;
    INC LR6 1 ;;
    BEQ LR6 {{ cr.ntiles }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; ADD LR7 LR7 {{ cr.wstride }} ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    ADD LR1 LR1 {{ cr.ichunks }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.m }} row ;;
    HALT ;;
next_chunk:
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; B chunk ;;
