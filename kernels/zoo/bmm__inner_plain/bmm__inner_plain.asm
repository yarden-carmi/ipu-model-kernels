    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR9 CR0 ;;
    INC LR10 127 ; SET LR12 CR0 ;;
    INC LR12 125 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR1 ;;
column:
    SET LR3 LR0 ; SET LR6 CR0 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
tile:
    {% if m % 128 != 0 %}
    SET LR10 CR0 ;;
    INC LR10 127 ;;
    BNE LR6 {{ cr.limits }}.L tile_bound_done ;;
    SET LR10 CR0 ;;
    INC LR10 {{ (m-1)%128 }} ;;
tile_bound_done:
    {% endif %}
    {% if m % 128 == 0 and k <= 128 %}
    SET LR7 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ;;
    DEC LR7 1 ;;
row_fast:
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.tails }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.tails }}.L ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ; ADD LR3 LR3 {{ cr.krows }} ; INC LR7 1 ; BLT.S LR7 LR12 row_fast ;;
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.tails }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.tails }}.L ; ADD LR3 LR3 {{ cr.krows }} ; INC LR7 1 ;;
    {% else %}
    SET LR7 CR0 ;;
row:
    {% if k > 128 %}
    SET LR8 LR3 ; SET LR15 LR5 ; SET LR13 CR1 ;;
    SET LR14 {{ cr.krows }} ;;
    DEC LR14 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; INC LR8 1 ; INC LR15 1 ;;
    {% if k > 256 %}
    INC LR13 1 ;;
k_middle:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR8 1 ; INC LR15 1 ; INC LR13 1 ; BLT.S LR13 LR14 k_middle ;;
    {% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.tails }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.tails }}.L ; ADD LR3 LR3 {{ cr.krows }} ;;
    {% else %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR11 ;;
    MULT.RC.VV LR11 R0 0 LR11 {{ cr.tails }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.tails }}.L ; ADD LR3 LR3 {{ cr.krows }} ;;
    {% endif %}
    INC LR7 1 ; BLT.S LR7 LR10 row ;;
    {% endif %}
    {% if m % 128 != 0 and m > 128 %}
    BEQ LR6 {{ cr.limits }}.L tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    B store_done ;;
tail_store:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% if m % 128 != 0 and m > 128 %}
store_done:
    {% endif %}
    INC LR2 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.limits }}.L tile ;;
    ADD LR5 LR5 {{ cr.bstep }} ; INC LR4 1 ; BLT.S LR4 {{ cr.limits }}.H column ;;
    ADD LR0 LR0 {{ cr.batcharows }} ; ADD LR1 LR1 {{ cr.batchbrows }} ; INC LR9 1 ; BLT.S LR9 {{ cr.totalbatch }} batch ;;
    HALT ;;
