    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR11 128 ; DEC LR10 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
    SET LR15 CR0 ;;
    INC LR15 125 ; SET LR14 CR0 ;;
    INC LR14 64 ;;
channel:
    SET LR12 LR1 ; SET LR5 LR2 ; SET LR6 CR0 ; LD.MULT R1 LR5 {{ cr.w }} ;;
    INC LR5 1 ;;
tile:
    MULT.RC.VE LR11 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR8 LR5 ; SET LR9 {{ cr.chunks }} ; SET LR3 LR12 ;;
chunk:
    SET LR4 LR3 ; SET LR7 CR0 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
row:
{% if (k // 64) % 2 == 0 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; ADD LR4 LR4 {{ cr.head_stride }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR7 LR15 row ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; INC LR8 1 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; ADD LR4 LR4 {{ cr.floor_stride }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; ADD LR4 LR4 {{ cr.head_stride }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR7 LR15 row ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; INC LR8 1 ;;
{% endif %}
    DEC LR9 1 ;;
    BEQ LR9 CR0 chunk_done ;;
    SET LR4 LR3 ; SET LR7 CR0 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
row_high:
{% if (k // 64) % 2 == 0 %}
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; ADD LR4 LR4 {{ cr.head_stride }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR7 LR15 row_high ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; INC LR8 1 ; INC LR3 1 ;;
{% else %}
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; ADD LR4 LR4 {{ cr.head_stride }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; ADD LR4 LR4 {{ cr.floor_stride }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR7 LR15 row_high ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.half }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.half }}.L ; INC LR7 1 ; INC LR8 1 ; INC LR3 1 ;;
{% endif %}
    DEC LR9 1 ;;
    BNE LR9 CR0 chunk ;;
chunk_done:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR6 1 ;;
    ADD LR12 LR12 {{ cr.tile_stride }} ;;
    BLT.S LR6 {{ cr.tiles }} tile ;;
    ADD LR2 LR2 {{ cr.wstride }} ;;
    SET LR1 CR0 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.n }} channel ;;
    HALT ;;
