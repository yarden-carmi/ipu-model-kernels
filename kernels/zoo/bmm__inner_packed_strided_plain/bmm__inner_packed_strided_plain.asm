{% if k <= 128 and n % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR13 125 ;;
fast_batch:
    SET LR5 CR0 ;;
fast_row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; SET LR6 CR0 ; SET LR7 LR1 ;;
fast_tile:
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
fast_column:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; BLT.S LR8 LR13 fast_column ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    BEQ LR6 {{ cr.lasttile }} fast_nextrow ;;
    INC LR3 1 ; INC LR6 1 ; B fast_tile ;;
fast_nextrow:
    INC LR3 1 ; INC LR5 1 ; INC LR0 1 ;;
    BLT.S LR5 {{ cr.m }} fast_row ;;
    ADD LR1 LR1 LR15 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.b }} fast_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR13 127 ;;
batch:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ; SET LR7 LR1 ;;
tile:
    SET LR8 CR0 ;;
column:
    SET LR9 LR0 ; SET LR10 LR7 ; SET LR11 CR0 ;;
kloop:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    INC LR11 1 ;;
    BEQ LR11 {{ cr.krows }} lastk ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.full }}.L ;;
    INC LR9 1 ; INC LR10 1 ;;
morek:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    INC LR11 1 ;;
    BEQ LR11 {{ cr.krows }} finalk ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ; INC LR9 1 ; INC LR10 1 ; B morek ;;
finalk:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.ktail }}.L ; B nextcolumn ;;
lastk:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.L ;;
nextcolumn:
    ADD LR7 LR7 {{ cr.krows }} ;;
    BNE LR6 {{ cr.lasttile }} fullcolumn ;;
    BEQ LR8 {{ cr.lastlane }} tailstore ;;
fullcolumn:
    BEQ LR8 LR13 fullstore ;;
    INC LR8 1 ; B column ;;
tailstore:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ntail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B nextrow ;;
fullstore:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR6 1 ; B tile ;;
nextrow:
    INC LR3 1 ; INC LR5 1 ; ADD LR0 LR0 {{ cr.krows }} ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR1 LR1 LR15 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.b }} batch ;;
    HALT ;;
{% endif %}
