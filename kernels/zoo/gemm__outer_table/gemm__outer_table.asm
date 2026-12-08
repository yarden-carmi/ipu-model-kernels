    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR15 LR8 ;;
    DEC LR15 1 ;;
batch:
    SET LR14 {{ cr.m }} ; SET LR1 LR12 ;;
    DEC LR14 1 ;;
pixel:
    INC LR1 1 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR7 {{ cr.tiles }} ; DEC LR5 1 ;;
    DEC LR7 1 ;;
tile:
    # Seed with bias and prime the first activation row in R0.
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SUB LR4 LR2 {{ cr.pitch }} ; SET LR6 {{ cr.k }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR6 1 ; INC LR11 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
tap:
    # Each MAC consumes R0 before its load replaces it with the next tap.
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; BEQ LR6 CR0 last_tap ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR6 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; B tap ;;
last_tap:
    # Avoid reading past K; load the clamp row instead.
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    BEQ LR7 CR0 last_tile ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    DEC LR14 1 ; BEQ LR14 CR0 next_batch ;;
    BEQ LR1 LR9 next_chunk ;;
    B pixel ;;
next_chunk:
    SET LR1 LR12 ; INC LR2 1 ; B pixel ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_step }} ; DEC LR15 1 ; BNE LR15 CR0 batch ;;
    HALT ;;
