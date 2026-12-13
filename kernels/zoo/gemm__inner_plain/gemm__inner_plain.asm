{% set full = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set sq = cr.scratch_qf ~ '.L' %}
{% set rq = cr.scratch_qf ~ '.H' %}
{% macro load_weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro mac(lane) %}MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
{% if not loop.last %}    INC LR0 1 ;;{% endif %}
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 127 ; INC LR9 125 ; SET LR10 CR0 ;;
    DEC LR10 1 ; DEC LR2 1 ; DEC LR5 1 ;;

row:
    SET LR4 LR10 ; SET LR7 LR10 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR6 LR2 ; SET LR12 {{ cr.chunks }} ; {{ load_weight() }} ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 LR10 ; INC LR6 1 ;;
lane:
    {{ mac('LR3') }} ; {{ load_weight() }} ; INC LR3 1 ; BLT.S LR3 LR9 lane ;;
    DEC LR12 1 ;;
    BEQ LR12 CR0 last_chunk ;;
    {{ mac('LR8') }} ; {{ load_weight() }} ; B chunk ;;
last_chunk:
    {{ mac('LR8') }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ rq }} {{ cr.tmp }} LR7 ;
    INC LR7 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;

    LD.MULT R0 LR0 {{ cr.norm }} ; SET LR7 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
sum_squares:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ rq }} ; AGG.SUM LR0 {{ full }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.tiles }} next_square ;;
    ACTIVATE.QUANTIZE rsqrt {{ one }} {{ sq }} {{ cr.tmp }} LR7 ;;
    SET LR2 LR6 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 1 ; SET LR13 LR7 ; SUB LR5 LR5 {{ cr.tiles }} ; LD.MULT R0 LR7 {{ cr.tmp }} ; B normalize ;;
next_square:
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ; B sum_squares ;;

normalize:
    LD.MULT R1 LR12 {{ cr.norm }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ rq }} ; ACC.ADD.FIRST ;;
    INC LR13 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.tmp }} LR13 ;;
    LD.MULT.CYCLIC LR13 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ sq }} ; ACC.ADD.FIRST ; DEC LR13 1 ; INC LR5 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR12 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.tiles }} normalize ;;
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
