    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR13 CR0 ;;
    INC LR13 2 ;;
batch:
    SET LR9 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.nblocks }} ; SET LR6 LR7 ;;
block:
    SET LR3 LR1 ; SET LR4 LR6 ; SET LR11 {{ cr.k }} ;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    SET LR2 CR0 ; SET LR14 LR11 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR11 LR12 preload ;;
    SET LR14 LR12 ;;
preload:
    DEC LR2 1 ; SUB LR11 LR11 LR14 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BEQ LR14 CR1 last ;;
    {# Consume the old cyclic row while loading its successor. MULT sees
       the incremented scalar index; the branch sees the old trip count. #}
loop:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; ADD LR4 LR4 {{ cr.nblocks }} ; DEC LR14 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BNE LR14 LR13 loop ;;
last:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; ADD LR4 LR4 {{ cr.nblocks }} ; INC LR3 1 ; BNE LR11 CR0 chunk ;;
finish:
    {% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 1 ; DEC LR5 1 ;;
    {% endmacro %}
    BEQ LR5 CR1 tail ;;
    {{ store(cr.full) }}
    INC LR10 1 ; B block ;;
tail:
    {{ store(cr.tails) }}
    INC LR10 1 ;;
    ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
