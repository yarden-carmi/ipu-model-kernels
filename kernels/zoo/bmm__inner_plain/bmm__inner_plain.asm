    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    DEC LR9 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; BEQ {{ cr.k }} {{ cr.special_k }} fast_head ;;
head:
    SET LR3 CR0 ;;
row:
    SET LR4 CR0 ;;
tile:
    SET LR5 LR1 ; ADD LR6 LR2 LR4 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ; SUB LR6 LR6 {{ cr.bstep }} ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR5 1 ; ADD LR6 LR6 {{ cr.bstep }} ;;
{% if k <= 32 %}
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
{% for i in range(k-1) %}
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
{% endfor %}
{% else %}
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.k }} store ;;
reduce:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; INC LR7 1 ;;
    BEQ LR8 LR9 reload ;;
continue:
    BLT.S LR7 {{ cr.k }} reduce ;;
{% endif %}
store:
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR1 LR1 {{ cr.astride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    B tile ;;
{% if k > 32 %}
reload:
    SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
    INC LR5 1 ;;
    B continue ;;
{% endif %}

# Stream the right-hand rows one ahead, with one multiply per word.
fast_head:
    SET LR3 CR0 ;;
fast_row:
    SET LR4 CR0 ;;
fast_tile:
    SET LR5 LR1 ; ADD LR6 LR2 LR4 ; SET LR7 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 CR0 ; SUB LR6 LR6 {{ cr.bstep }} ;;
    DEC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ; INC LR5 1 ;;
    SET LR9 CR0 ;;
    INC LR9 126 ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ; INC LR8 1 ;;
fast_chunk_loop:
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ; INC LR8 1 ; BLT.S LR8 LR9 fast_chunk_loop ;;
    INC LR7 1 ;;
    SET LR9 CR0 ;;
    INC LR9 11 ;;
    BEQ LR7 LR9 fast_tail ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 CR0 ;;
    DEC LR8 1 ; SET LR9 CR0 ; INC LR5 1 ;;
    INC LR9 126 ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ; INC LR8 1 ;;
    B fast_chunk_loop ;;
fast_tail:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR8 1 ; INC LR9 89 ;;
fast_tail_loop:
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.bstep }} ; INC LR8 1 ; BLT.S LR8 LR9 fast_tail_loop ;;
    MULT.RC.VE LR0 LR8 0 LR0 CR0.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} fast_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR1 LR1 {{ cr.astride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.m }} fast_row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.b }} fast_head ;;
    HALT ;;
fast_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    B fast_tile ;;
