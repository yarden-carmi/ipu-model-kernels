{% set full = cr.ds ~ '.L' %}
{% set tail = cr.ds ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qm = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}

{# The dynamic multiplier cannot read R_ACC. Round and forward just one
   tile through scratch; never materialize the full GEMM output. #}
{% macro finish(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qm }} {{ cr.tmp }} LR0 ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ qm }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR5 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR11 ; DEC LR7 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_lane }} lane ;;
    INC LR2 1 ; BNE LR7 CR0 chunk ;;
{% if s0_n % 128 %}
    BEQ LR6 {{ cr.tile_last }} last_tile ;;
    {{ finish(full) }}
    INC LR5 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; B tile ;;
last_tile:
    {{ finish(tail) }}
    INC LR5 1 ;;
{% else %}
    {{ finish(full) }}
    INC LR5 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR6 {{ cr.tile_last }} tile ;;
{% endif %}
    SET LR8 LR2 ; INC LR10 1 ; BLT.S LR10 {{ cr.row_last }} row ;;
    HALT ;;
