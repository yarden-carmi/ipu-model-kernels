    {# out = Q(Q(dot) + in1) + in2, kept in the accumulator (one rounding at the store).
       Per 128-wide n tile: dot over chunks*128 k rows (lanes = n, scalar in0[k] broadcast from R0),
       then add in1 and in2 rows by multiplying by 1 and accumulating. w rows tile-major. #}
    {% set full = cr.full ~ '.L' %}
    {% set qi = cr.qf_in0 ~ '.L' %}
    {% set qi1 = cr.qf_in1 ~ '.L' %}
    {% set qi2 = cr.qf_in2 ~ '.L' %}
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
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi1 }} ; ACC.ADD ;;
    LD.MULT R0 LR5 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi2 }} ; ACC.ADD ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR5 ;;
    HALT ;;
