    {# out[n] = in1[n] * Q(sum_k in0[k] * w[n,k]), Q = e2 quantize (the stored dot product).
       Per 128-wide n tile: accumulate the dot over chunks*128 k rows (one w row per word pair, lanes = n,
       scalar in0[k] broadcast from R0), quantize it to tmp, reload it into R_CYCLIC, multiply by in1 (R0),
       quantize to out0. w rows: tile-major, chunks*128 rows per tile. #}
    {% set full = cr.full ~ '.L' %}
    {% set qi = cr.qf_in0 ~ '.L' %}
    {% set qo = cr.qf_out0 ~ '.L' %}
    {% set act = act_out0 | default('identity') %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{ cr.tiles }} ; INC LR7 126 ;;
tile:
    SET LR2 CR0 ; SET LR9 {{ cr.chunks }} ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR7 lane ;;
    INC LR2 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 chunk ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR5 ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR5 ;;
    HALT ;;
