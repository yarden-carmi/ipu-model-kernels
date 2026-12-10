{% set k = s2_channels // 128 %}
{% set q = cr.qf_norm ~ '.L' %}
{% set cq = cr.qf_constants ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = 'CR15.L' %}
{% set one = cr.scalar ~ '.L' %}
{% set tmp = cr.tmp %}
{% macro pos(r,n) %}
    SET {{ r }} CR0 ;;
    {% if n %}INC {{ r }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro ve(op,fmt=q,flags='') %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{{ flags }}
{% endmacro %}
{% macro vv(slot,op,reg='R0') %}
    MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro store(reg,ds=full,act='identity') %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ tmp }} {{ reg }}
{% endmacro %}
{% macro split(hi,lo,ds=full) %}
    {{ store(hi,ds) }} ;;
    LD.MULT R0 {{ hi }} {{ tmp }} ;;
    {{ ve('SUB') }} ; {{ store(lo,ds) }} ;;
{% endmacro %}
{% macro broadcast(reg,slot) %}
    LD.MULT R0 {{ reg }} {{ tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; {{ store(reg) }} ;;
    LD.MULT.CYCLIC {{ reg }} {{ tmp }} {{ slot }} ;;
{% endmacro %}
{% macro pair_start() %}
    SET LR2 CR0 ; SET LR3 CR1 ;;
{% endmacro %}
{% macro pair_next() %}
    INC LR2 2 ; INC LR3 2
{% endmacro %}
{# LR2/LR3 select paired scratch rows; LR6/LR7 are scalar work rows. #}
    INC LR9 128 ; INC LR10 128 ; INC LR11 128 ;;
    INC LR10 128 ; INC LR11 128 ;;
    INC LR11 128 ; INC LR6 {{ 2*k }} ; INC LR7 {{ 2*k+1 }} ;;
    INC LR12 {{ 2*k+2 }} ; INC LR13 {{ 2*k+3 }} ;;
{% for i in range(5) %}
    {% if i %}INC LR5 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR5 ;;
{% endfor %}
row_loop:
    SET LR8 LR1 ; ADD LR4 LR1 {{ cr.rows }} ; SET LR2 CR0 ;;
    SET LR3 CR1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% for i in range(k) %}
    {{ ve('ADD.FIRST',iq) }} ; LD.MULT R0 LR8 {{ cr.constants }} ;;
    {{ ve('ADD',cq) }} ; LD.MULT R0 LR4 {{ cr.constants }} ;;
    {{ ve('ADD',cq) }} ; INC LR8 1 ; INC LR4 1 ; {{ store('LR2') }} ;;
    LD.MULT R0 LR2 {{ tmp }} ;;
    {{ ve('SUB') }} ; {{ store('LR3') }}{% if not loop.last %} ; LD.MULT R0 LR8 {{ cr.in0 }}{% endif %} ;;
    {% if not loop.last %}{{ pair_next() }} ;;{% endif %}
{% endfor %}
    SET LR2 CR0 ; LD.MULT R0 LR0 {{ tmp }} ;;
{% for i in range(2*k) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ tmp }}{% endif %} ;;
{% endfor %}
{# Multiply a two-piece scalar reduction by the two-piece reciprocal count. #}
{% macro average() %}
    {{ split('LR6','LR7',one) }}
    {{ broadcast('LR6','LR0') }}
    {{ broadcast('LR7','LR9') }}
    {{ pos('LR5',4*k) }}
    LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ vv('LR0','ADD.FIRST') }} ;;
    {{ vv('LR9','ADD') }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ vv('LR0','ADD') }} ;;
    {{ vv('LR9','ADD') }} ;;
{% endmacro %}
    {{ average() }}
    {{ split('LR6','LR7') }}
    LD.MULT.CYCLIC LR6 {{ tmp }} LR0 ;;
    LD.MULT.CYCLIC LR7 {{ tmp }} LR9 ;;
    {{ pair_start() }}
{% for i in range(k) %}
    LD.MULT R0 LR2 {{ tmp }} ;;
    {{ ve('ADD.FIRST') }} ; LD.MULT R0 LR3 {{ tmp }} ;;
    {{ ve('ADD') }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    {{ split('LR2','LR3') }}
    {% if not loop.last %}{{ pair_next() }} ;;{% endif %}
{% endfor %}
    {{ pair_start() }}
{% for i in range(k) %}
    LD.MULT.CYCLIC LR2 {{ tmp }} LR10 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; LD.MULT R0 LR3 {{ tmp }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ tmp }} LR10 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; {{ pair_next() }}{% endif %} ;;
{% endfor %}
    {{ average() }}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ ve('ADD') }} ; {{ store('LR12',full,'rsqrt') }} ;;
    {{ split('LR6','LR7') }}
    LD.MULT.CYCLIC LR12 {{ tmp }} LR11 ;;
    LD.MULT R0 LR6 {{ tmp }} ;;
    {{ vv('LR11','ADD.FIRST') }} ; LD.MULT R0 LR7 {{ tmp }} ;;
    {{ vv('LR11','ADD') }} ;;
    {{ split('LR6','LR7') }}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ ve('ADD.FIRST') }} ; LD.MULT R0 LR6 {{ tmp }} ;;
    {{ vv('LR11','SUB') }} ; LD.MULT R0 LR7 {{ tmp }} ;;
    {{ vv('LR11','SUB') }} ; {{ store('LR6') }} ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR6 {{ tmp }} LR9 ;;
    LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ vv('LR9','ADD.FIRST') }} ; {{ store('LR7') }} ;;
    LD.MULT R0 LR7 {{ tmp }} ;;
    {{ vv('LR11','ADD.FIRST') }} ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    {{ split('LR12','LR13') }}
    LD.MULT.CYCLIC LR12 {{ tmp }} LR11 ;;
    LD.MULT.CYCLIC LR13 {{ tmp }} LR10 ;;
    {{ pair_start() }}
    SET LR14 CR0 ;;
{% for i in range(k) %}
    LD.MULT R0 LR2 {{ tmp }} ;;
    {{ vv('LR11','ADD.FIRST') }} ; LD.MULT R0 LR3 {{ tmp }} ;;
    {{ vv('LR11','ADD') }} ;;
    {{ vv('LR10','ADD') }} ; LD.MULT R0 LR2 {{ tmp }} ;;
    {{ vv('LR10','ADD') }} ;;
    {{ split('LR6','LR7') }}
    LD.MULT.CYCLIC LR6 {{ tmp }} LR0 ;;
    LD.MULT.CYCLIC LR7 {{ tmp }} LR9 ;;
    SET LR5 LR14 ; LD.MULT R0 LR14 {{ cr.norm }} ;;
    {{ vv('LR0','ADD.FIRST') }} ;;
    {{ vv('LR9','ADD') }} ; INC LR5 {{ k }} ; LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ vv('LR0','ADD') }} ;;
    {{ vv('LR9','ADD') }} ; INC LR5 {{ k }} ; LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ ve('ADD') }} ; INC LR5 {{ k }} ; LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ ve('ADD') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 {% if not loop.last %}; INC LR14 1 ;; {{ pair_next() }}{% endif %} ;;
{% endfor %}
    BLT.S LR1 {{ cr.rows }} row_loop ;;
    HALT ;;
