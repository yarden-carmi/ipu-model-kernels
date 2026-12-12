{# Broadcast the scalar from the handed outer-packed layout. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR13 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR8 LR13 ; SET LR11 LR15 ; SET LR7 {{ cr.dim1 }} ;;
    SET LR14 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR3 LR11 ; SET LR9 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR9 1 ;;
    {% if k > 1 %}
scalar:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.instep }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR9 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR9 CR0 scalar ;;
    {% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    DEC LR10 1 ; BEQ LR10 CR1 finish ;;
    DEC LR7 1 ; BEQ LR7 CR1 next_batch ;;
    INC LR14 1 ; INC LR11 1 ;;
normalize:
    BLT.S LR11 {{ cr.width }} lane_ok ;;
    SUB LR11 LR11 {{ cr.width }} ; INC LR8 1 ;;
    B normalize ;;
lane_ok:
    B row ;;
next_batch:
    SET LR15 CR0 ;;
    SET LR12 {{ cr.k }} ; SET LR1 CR0 ;;
batch_step:
    ADD LR1 LR1 {{ cr.instep }} ; DEC LR12 1 ; BNE LR12 CR1 batch_step ;;
    ADD LR13 LR13 LR1 ; B batch ;;
finish:
    HALT ;;
