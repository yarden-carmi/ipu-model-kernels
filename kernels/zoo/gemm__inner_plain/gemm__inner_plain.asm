{% set f = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qs = cr.scratch_qf ~ '.L' %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(lane) %}MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR14 1 ;{% endif %} LD.LUT {{ i }} CR0 LR14 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 {{ cr.tiles }} ; SET LR13 CR0 ;;
    INC LR11 125 ; DEC LR12 1 ; INC LR13 1 ;;
    DEC LR8 1 ; DEC LR10 1 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR6 {{ cr.chunks }} ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR2 1 ;;
    DEC LR3 1 ; {{ load_weight() }} ;;
lane:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ load_weight() }} ; BLT.S LR3 LR11 lane ;;
    {{ mac('LR3') }} ; INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ f }} {{ qs }} {{ cr.tmp }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ; ADD LR7 LR5 {{ cr.tiles }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qs }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ f }} {{ qs }} {{ cr.tmp }} LR7 ;;
    INC LR5 1 ; BLT.S LR5 LR12 tile ;;
    SET LR8 LR2 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
{% if s0_n > 128 %}
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ qs }} ; AGG.SUM.FIRST LR0 {{ f }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
{% if s0_n > 256 %}
    SUB LR6 LR12 CR1 ;;
reduce:
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ qs }} ; AGG.SUM LR0 {{ f }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ; BLT.S LR5 LR6 reduce ;;
{% endif %}
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ qs }} ; AGG.SUM LR0 {{ f }} ; INC LR5 1 ;;
{% else %}
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ qs }} ; AGG.SUM.FIRST LR0 {{ f }} ; INC LR5 1 ;;
{% endif %}
    ADD LR5 LR5 {{ cr.tiles }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qs }} {{ cr.tmp }} LR5 ; LD.MULT.CYCLIC LR0 {{ cr.norm_constants }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qs }} ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.norm_constants }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qs }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ one }} {{ qs }} {{ cr.tmp }} LR5 ;;
    SET LR7 LR5 ; INC LR5 1 ; SET LR14 LR10 ;;
    SUB LR14 LR14 LR12 ; SET LR9 CR0 ;;
output_tile:
    LD.MULT R0 LR7 {{ cr.tmp }} ; ADD LR6 LR9 LR9 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qs }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ qs }} {{ cr.tmp }} LR5 ; LD.MULT R0 LR6 {{ cr.gamma }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qs }} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.gamma }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qs }} ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.tmp }} ; ADD LR4 LR9 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qs }} {{ cr.tmp }} LR5 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qs }} ; ACC.ADD.FIRST ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qs }} {{ cr.tmp }} LR5 ; DEC LR6 1 ; LD.MULT R0 LR6 {{ cr.gamma }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    DEC LR5 1 ; LD.MULT R1 LR5 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qs }} ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR0 {{ f }} {{ qs }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ; INC LR9 1 ; BLT.S LR9 LR12 output_tile ;;
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
