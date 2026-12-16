{# Reduce a query/key pair into successive lanes of the output row. #}
    SET LR0 CR0 ; SET LR1 {{ cr.keyoffset }} ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR12 CR0 ; SET LR14 CR1 ;;
    INC LR14 1 ; SET LR13 CR0 ;;
head:
    SET LR4 {{ cr.n }} ; SET LR5 LR1 ;;
column:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 LR0 ; SET LR7 {{ cr.m }} ;;
    BEQ LR2 CR0 tile ;;
    SET LR15 LR2 ; SET LR8 CR0 ; SET LR11 {{ cr.k }} ;;
    DEC LR15 1 ; DEC LR8 1 ;;
gather_key:
    MULT.EE LR15 CR1 0 LR13 {{ cr.dotds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotds }}.H ; INC LR15 1 ; INC LR8 1 ; DEC LR11 1 ; BNE LR11 CR1 gather_key ;;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR13 ;;
    LD.MULT R0 LR13 {{ cr.packed }} ;;
tile:
    SET LR8 CR0 ; SET LR9 LR7 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S LR9 LR10 tile_ready ;;
    SET LR9 LR10 ;;
tile_ready:
    SET LR11 LR9 ; DEC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
    BEQ LR11 CR1 dot_done ;;
dot:
    MULT.RC.VV LR2 R0 0 LR13 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotds }}.L ; INC LR8 1 ; DEC LR11 1 ; BNE LR11 LR14 dot ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ; ADD LR6 LR6 {{ cr.rowsteps }}.L ;;
dot_done:
    MULT.RC.VV LR2 R0 0 LR13 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotds }}.L ; INC LR8 1 ; ADD LR6 LR6 {{ cr.rowsteps }}.L ;;
    BLT.S LR9 LR10 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
stored:
    INC LR12 1 ; SUB LR7 LR7 LR9 ; BGT.S LR7 LR9 tile ;;
    ADD LR5 LR5 {{ cr.rowsteps }}.H ; DEC LR4 1 ; BNE LR4 CR1 column ;;
    ADD LR2 LR2 {{ cr.k }} ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR2 LR15 head ;;
    DEC LR2 128 ; INC LR0 1 ; INC LR1 1 ;;
    B head ;;
done:
    HALT ;;
