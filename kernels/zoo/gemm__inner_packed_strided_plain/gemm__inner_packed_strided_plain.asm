    SET LR0 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ; SET LR15 {{ cr.bm1 }} ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR6 CR0 ;;
    INC LR6 127 ;;
batch:
    SET LR7 CR1 ; SET LR9 {{ cr.nm1 }} ;;
channel:
    SET LR2 LR14 ; SET LR8 CR0 ;;
tile:
{% if k == 384 %}
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
{% endif %}
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 CR0 ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if k == 384 %}
    SET LR4 LR7 ; SET LR12 LR11 ;;
    INC LR4 1 ; INC LR12 128 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR11 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR12 ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR2 1 ;;
{% else %}
row:
    SET LR4 LR7 ; SET LR5 {{ cr.chunks }} ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR2 1 ; INC LR4 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 row_done ; LD.MULT R0 LR4 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B dot ;;
{% endif %}
row_done:
    INC LR3 1 ; INC LR8 1 ; BEQ LR8 {{ cr.mm1 }} last_tile ;;
    BLT.S LR3 LR11 row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR7 LR7 {{ cr.wrows }} ; DEC LR9 1 ; BNE LR9 CR0 channel ;;
    ADD LR14 LR14 {{ cr.batchrows }} ; DEC LR15 1 ; BNE LR15 CR0 batch ;;
    HALT ;;
