{% set f = cr.full ~ '.L' %}
{% set t = cr.full ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qs = cr.scratch_qf ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{# A packed input row supplies 128 consecutive K scalars. The load and
   scalar selector see updated counters; the branch sees the old counter. #}
{% macro gemm(i, ds) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR8 ; SET LR7 {{ cr.s0_k }} ;;
chunk_{{ i }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR11 ;;
lane_{{ i }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 1 ; BNE LR3 {{ cr.last_lane }} lane_{{ i }} ;;
    INC LR2 1 ; SUB LR7 LR7 LR14 ; BNE LR7 LR14 chunk_{{ i }} ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qr }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.temp }} LR9 ; INC LR6 1 ;;
    INC LR9 1 ;;
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR13 1 ;{% endif %} LD.LUT {{ i }} CR0 LR13 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR15 CR0 ; SET LR11 CR0 ;;
    INC LR15 128 ;;
    INC LR15 128 ; DEC LR11 1 ;;
row:
    SET LR14 CR0 ;; INC LR14 64 ;;
    SET LR4 CR0 ; SET LR6 LR5 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for i in range(tiles) %}
    {{ gemm(i, t if loop.last else f) }}
{% endfor %}
    SET LR8 LR2 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR9 {{ cr.temp }} LR0 ;;
{% for i in range(tiles) %}
{% set ds = t if loop.last else f %}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ qs }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR9 1{% if not loop.last %} ; LD.MULT.CYCLIC LR9 {{ cr.temp }} LR0{% endif %} ;;
{% endfor %}
    SET LR14 CR0 ;; INC LR14 128 ;;
    ACTIVATE.QUANTIZE identity {{ f }} {{ qs }} {{ cr.temp }} LR9 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.norm }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.temp }} ;;
    MULT.RC.VE LR14 LR0 0 LR0 {{ f }} {{ qs }} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.norm }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qs }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ f }} {{ qs }} {{ cr.temp }} LR9 ;;
    LD.MULT R1 LR9 {{ cr.temp }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.temp }} LR15 ;;
{% for i in range(tiles) %}
{% set ds = t if loop.last else f %}
    MULT.RC.VE LR15 LR14 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.temp }} LR6 ; LD.MULT R0 LR6 {{ cr.weight }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.temp }} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR6 1{% if not loop.last %} ; LD.MULT.CYCLIC LR6 {{ cr.temp }} LR15{% endif %} ;;
    INC LR5 1 ;;
{% endfor %}
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
