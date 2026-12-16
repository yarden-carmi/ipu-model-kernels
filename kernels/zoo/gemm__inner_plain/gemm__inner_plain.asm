{#- gemm then elementwise multiply: out = in1 * (in0 @ W^T), k = 576, n = 1536 (12 tiles of 128 outputs).
    Per output tile: the accumulator sums in0[kk] * w-row(t, kk) over kk = 0..575, one word per kk, with
    w streamed through R_CYCLIC one row ahead. in0 scalars come from R0/R1 only (256 values), so the k range is
    cut into segments of 256, 256 and 64 with R0/R1 reloaded between them. The tile sum is stored to scratch y,
    then multiplied by the in1 row. -#}
{% macro mac(label, lastm) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ lastm }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR9 CR0 ;;
    SET LR5 CR0 ; SET LR6 {{ cr.tiles }} ;;
tile:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR4 LR9 ; SET LR3 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
lane1:
    {{ mac('lane1', cr.lastA) }}
    ADD LR2 LR1 CR1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ; INC LR2 1 ;;
    LD.MULT R1 LR2 {{ cr.in0 }} ;;
lane2:
    {{ mac('lane2', cr.lastA) }}
    INC LR2 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane3:
    {{ mac('lane3', cr.lastC) }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.y }} LR5 ;;
    INC LR5 1 ; ADD LR9 LR9 {{ cr.s0_k }} ; DEC LR6 1 ;;
    BNE LR6 CR0 tile ;;
    SET LR5 CR0 ; SET LR6 {{ cr.tiles }} ;;
mul:
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR4 LR5 ;;
    LD.MULT.CYCLIC LR4 {{ cr.y }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 mul ;;
    HALT ;;
