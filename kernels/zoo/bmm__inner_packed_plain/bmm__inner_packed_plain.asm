    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; SET LR12 CR0 ;;
    INC LR12 125 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR1 ;;
    {% if k == 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR10 ;;
    {% endif %}
tile:
    {% if k == 128 and n % 128 == 0 %}
    SET LR6 CR0 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    DEC LR6 1 ;;
fastcolumn:
    MULT.RC.VV LR10 R0 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ; INC LR5 1 ; BLT.S LR6 LR12 fastcolumn ;;
    MULT.RC.VV LR10 R0 0 LR10 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.L ; INC LR6 1 ; INC LR5 1 ;;
    {% else %}
    SET LR6 CR0 ;;
column:
    SET LR7 LR0 ; SET LR8 LR5 ; SET LR9 CR0 ;;
kloop:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    {% if k > 128 %}
    BEQ LR9 {{ cr.krows }} lastk ;;
    {% endif %}
lastk:
    MULT.RC.VV LR9 R0 0 LR10 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.ktail }}.L ; INC LR5 1 ;;
    INC LR6 1 ; BLT.S LR6 LR11 column ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.tiles }} tile ;;
    ADD LR0 LR0 {{ cr.batcharows }} ; ADD LR1 LR1 {{ cr.batchbrows }} ; INC LR2 1 ; BLT.S LR2 {{ cr.totalbatch }} batch ;;
    HALT ;;
