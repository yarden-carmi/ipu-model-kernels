{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set work = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set scalar = cr.single ~ '.H' %}
{% set act = 'relu' if act_out0 | default('identity') == 'identity' else act_out0 %}
{% macro power(delta,slot) %}
{% for i in range(delta) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} {{ slot }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro coefficient(base,unit,count) %}
    LD.MULT R0 {{ base }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 {{ unit }} {{ cr.tmp }} ;;
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ unit }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR14 CR0 ; SET LR5 CR0 ;;
    INC LR6 5 ; INC LR14 6 ; INC LR5 4 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ power(5,'LR6') }}
{{ power(3,'LR5') }}
{{ power(4,'LR14') }}
    {# log2(e) ≈ 1 + 14/32 + 1/256 + 5/4096. #}
{{ coefficient('LR0','LR6',14) }}
{{ coefficient('LR5','LR14',5) }}
    SET LR13 CR0 ; SET LR1 CR1 ; SET LR8 {{ cr.K }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; DEC LR8 1 ; DEC LR4 1 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; INC LR13 128 ; SUB LR7 LR8 CR1 ; INC LR11 128 ;;
    INC LR11 128 ;;

{% macro maximum(ds, first, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }} {{ extra }} ;;
{% endmacro %}
{% macro exponential(ds, extra='', preload='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST {{ preload }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ work }} {{ cr.roots }} LR3 {{ extra }} ;;
{% endmacro %}
{% macro sum(ds, first, extra='') %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ work }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} {{ extra }} ;;
{% endmacro %}
{% macro output(ds, extra='') %}
    MULT.RC.VE LR11 LR13 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 {{ cr.zero_guard }} 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}

row:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR9 LR2 LR7 ; SET LR10 LR2 ; SET LR3 CR0 ;;
    DEC LR3 1 ; BEQ LR8 CR0 max_one ;;
{{ maximum(full,true,'; LD.MULT R0 LR10 ' ~ cr.in0 ~ ' ; INC LR10 1 ; BEQ LR10 LR9 max_tail') }}
max_full:
{{ maximum(full,false,'; LD.MULT R0 LR10 ' ~ cr.in0 ~ ' ; INC LR10 1 ; BLT.S LR10 LR9 max_full') }}
max_tail:
{{ maximum(tail,false,'; ACTIVATE.QUANTIZE relu ' ~ scalar ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR1 ; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; B exp_first') }}
max_one:
{{ maximum(tail,true,'; ACTIVATE.QUANTIZE relu ' ~ scalar ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR1') }}
    LD.MULT R1 LR1 {{ cr.tmp }} ; B exp_tail ;;
exp_first:
{{ exponential(full,'; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR2 1 ; INC LR3 1 ; BEQ LR2 LR9 exp_tail','; LD.MULT R1 LR1 ' ~ cr.tmp) }}
exp_full:
{{ exponential(full,'; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR2 1 ; INC LR3 1 ; BLT.S LR2 LR9 exp_full') }}
exp_tail:
{{ exponential(tail,'; INC LR3 1 ; INC LR2 1') }}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR11 ; SET LR3 CR0 ; BEQ LR8 CR0 sum_one ;;
{{ sum(full,true,'; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR11 ; INC LR3 1 ; BEQ LR3 LR7 sum_tail') }}
sum_full:
{{ sum(full,false,'; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR11 ; INC LR3 1 ; BLT.S LR3 LR7 sum_full') }}
sum_tail:
{{ sum(tail,false,'; ACTIVATE.QUANTIZE reciprocal ' ~ scalar ~ ' ' ~ work ~ ' ' ~ cr.tmp ~ ' LR0 ; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR11 ; SET LR3 CR0 ; B output_setup') }}
sum_one:
{{ sum(tail,true,'; ACTIVATE.QUANTIZE reciprocal ' ~ scalar ~ ' ' ~ work ~ ' ' ~ cr.tmp ~ ' LR0') }}
output_setup:
    LD.MULT R1 LR0 {{ cr.tmp }} ; BEQ LR8 CR0 output_tail ;;
output_full:
{{ output(full,'; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR11 ; INC LR3 1 ; BLT.S LR3 LR7 output_full') }}
output_tail:
{{ output(tail,'; BLT.S LR2 ' ~ cr.M ~ ' row') }}
    HALT ;;
