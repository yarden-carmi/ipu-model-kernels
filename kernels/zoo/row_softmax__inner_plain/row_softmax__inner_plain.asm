{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro lut(table) %}
    SET LR15 CR0 ;;
{% for i in range(5) %}
    {% if not loop.first %}INC LR15 1 ; {% endif %}LD.LUT {{ i }} {{ table }} LR15 ;;
{% endfor %}
{% endmacro %}
{% macro halve(count, slot) %}
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} {{ slot }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro coefficient(base, unit, count) %}
    LD.MULT R0 {{ base }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 {{ unit }} {{ cr.tmp }} ;;
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ unit }}{% endif %} ;;
{% endfor %}
{% endmacro %}

{# LR0 is zero; LR13 selects cyclic slot 1 or scalar R1[0]. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR1 CR1 ; SET LR6 CR1 ;;
    INC LR6 4 ; SET LR14 LR6 ; SET LR5 CR0 ;;
    INC LR14 6 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    SET LR10 LR13 ; SET LR11 CR0 ;;
    INC LR10 128 ; INC LR11 8 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB.FIRST ;;
{% for i in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR11{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR10 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{{ halve(1, 'LR1') }}
{{ halve(4, 'LR6') }}
{{ halve(4, 'LR5') }}
{{ halve(4, 'LR14') }}
{{ coefficient('LR1', 'LR6', 7) }}
{{ coefficient('LR5', 'LR14', 5) }}
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; SET LR8 {{ cr.K }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ;;

row:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR4 LR2 ; ADD LR9 LR2 LR7 ; BEQ LR8 CR0 max_only ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR7 CR0 max_tail ;;
max_full:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR4 LR9 max_full ;;
max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; B max_ready ;;
max_only:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
max_ready:
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR1 ; SET LR4 LR2 ; SET LR3 CR0 ;;
{{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR1 {{ cr.tmp }} ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR8 CR0 exp_tail ;;

{# Compute exp((x-max)/2), then square for the denominator. #}
{% macro exponent(ds, next='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {{ next }} ;;
{% endmacro %}
exp_full:
{{ exponent(full, '; INC LR4 1 ; LD.MULT R0 LR4 ' ~ cr.in0 ~ ' ; BLT.S LR3 LR7 exp_full') }}
exp_tail:
{{ exponent(tail) }}

{{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ; SET LR3 CR0 ; BEQ LR8 CR0 sum_only ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; BEQ LR7 CR0 sum_tail ;;
sum_full:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; BLT.S LR3 LR7 sum_full ;;
sum_tail:
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; B sum_ready ;;
sum_only:
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
sum_ready:
    ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0 ; SET LR3 CR0 ; SUB LR4 LR2 CR1 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ; BEQ LR8 CR0 norm_tail ;;
{% macro normalize(ds, next='') %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.exps }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.exps }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {{ next }} ;;
{% endmacro %}
norm_full:
{{ normalize(full, '; INC LR3 1 ; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; BLT.S LR3 LR7 norm_full') }}
norm_tail:
{{ normalize(tail, '; ADD LR2 LR2 ' ~ cr.K) }}
    BLT.S LR2 {{ cr.M }} row ;;
    HALT ;;
