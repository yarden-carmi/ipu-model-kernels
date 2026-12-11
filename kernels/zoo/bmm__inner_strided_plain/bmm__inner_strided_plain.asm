{# Pack each head's query and key rows into rows beginning at lane zero. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
head_pack:
    SET LR4 CR0 ; SET LR5 LR1 ;;
pack_row:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dot }}.L {{ cr.qf_in0 }}.L {{ cr.query }} LR3 ;;
    ADD LR6 LR5 {{ cr.keyoff }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dot }}.L {{ cr.qf_in0 }}.L {{ cr.key }} LR3 ;;
    INC LR3 1 ; ADD LR5 LR5 {{ cr.stride }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.m }} pack_row ;;
    ADD LR2 LR2 {{ cr.k }} ;;
    BLT.S LR2 LR10 pack_next ;;
    DEC LR2 128 ; INC LR1 1 ;;
pack_next:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.b }} head_pack ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; DEC LR10 1 ; DEC LR4 1 ;;
head:
    SET LR5 CR0 ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.query }} LR0 ; SET LR6 CR0 ; SET LR7 LR3 ;;
    BEQ LR12 CR0 fast_tile ;;
tile:
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
col:
    LD.MULT R0 LR7 {{ cr.key }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; INC LR7 1 ; INC LR9 1 ; INC LR6 1 ;;
    BEQ LR6 {{ cr.n }} last ;;
    BLT.S LR9 LR10 col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; B tile ;;
fast_tile:
    SET LR9 CR0 ; SET LR11 CR0 ;;
    DEC LR9 1 ; INC LR11 125 ; LD.MULT R0 LR7 {{ cr.key }} ;;
fast_col:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; LD.MULT R0 LR7 {{ cr.key }} ; INC LR9 1 ; INC LR7 1 ; BLT.S LR9 LR11 fast_col ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; INC LR9 1 ; INC LR6 128 ; INC LR7 1 ;;
    BEQ LR6 {{ cr.n }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; B fast_tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR3 LR3 {{ cr.m }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.b }} head ;;
    HALT ;;
