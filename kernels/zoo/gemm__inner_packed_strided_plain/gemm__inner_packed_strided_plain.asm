{% set t = s0_n // 128 %}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_norm ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% macro at(r, n) %}
    SET {{ r }} CR0 ;;
    {% if n %}INC {{ r }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro ve(op, fmt=q) %}MULT.VE LR0 CR1 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}{% endmacro %}
{% macro rc(slot,op) %}MULT.RC.VE {{ slot }} CR1 0 LR0 {{ f }} {{ q }} ; ACC.{{ op }}{% endmacro %}
{% macro vv(slot,op) %}MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ q }} ; ACC.{{ op }}{% endmacro %}
{% macro store(ds=f) %}ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1{% endmacro %}
{% macro split(ds=f) %}
    {{ store(ds) }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ ve('SUB') }} ; {{ store(ds) }} ; INC LR1 1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% macro mac(scalar, first=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    {{ at('LR14',127) }}
    {{ at('LR11',128) }}
    {{ at('LR12',256 - 1) }}
    INC LR12 1 ;;
    {% for i in range(5) %}
    {{ at('LR1',i) }}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR1 ;;
    {% endfor %}
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR9 LR5 ;;
    SET LR1 CR0 ; DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ;;
    {{ mac('CR1', true) }} ;;
    {{ mac('CR1') }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    {{ mac('LR3') }} ; INC LR3 1 ;;
    {{ mac('LR3') }} ; BLT.S LR3 LR14 lane ;;
    INC LR2 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 chunk ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    {{ ve('ADD',qr) }} ; {{ split() }}
    DEC LR6 1 ; DEC LR4 1 ; INC LR5 1 ;;
    BNE LR6 CR0 tile ;;
    SET LR8 LR2 ; SET LR5 LR9 ;;

    {# Average both pieces of the residual sum; keep the mean as two
       broadcast pieces so centering does not lose low-order terms. #}
    SET LR1 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.norm }} LR12 ;;
    {% for i in range(2*t) %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ f }} ; INC LR1 1 ;;
    {% endfor %}
    {{ split(cr.full ~ '.H') }}
    {% for i in range(2) %}
    {{ at('LR1',2*t+i) }}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; {{ store() }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ 'LR0' if i == 0 else 'LR11' }} ;;
    {% endfor %}
    SET LR1 CR0 ;;
    {% for i in range(t) %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ ve('ADD.FIRST') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR1 1 ;;
    {{ ve('ADD') }} ; DEC LR1 1 ;;
    {{ rc('LR0','SUB') }} ;;
    {{ rc('LR11','SUB') }} ; {{ split() }}
    {% endfor %}

    {# Accumulate (hi + lo)^2 and convert the scalar variance to a
       broadcast reciprocal standard deviation. #}
    SET LR1 CR0 ;;
    {% for i in range(t) %}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR1 1 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ f }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
    {% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
    {% endfor %}
    MULT.RC.VS LR11 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR1 1 ;;
    {% endfor %}
    {{ split(cr.full ~ '.H') }}
    {% for i in range(2) %}
    {{ at('LR1',2*t+i) }}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR12 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    {% endfor %}
    SET LR13 CR1 ;;
    LD.MULT R0 LR13 {{ cr.norm }} ;;
    {{ ve('ADD') }} ; ACTIVATE.QUANTIZE rsqrt {{ f }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    INC LR1 1 ;;
    {# Newton correction: y += y * (1 - v*y*y) / 2. The variance
       and the seed square each use two pieces to avoid rounding v*y*y. #}
    {{ split() }}
    {{ at('LR1',2*t) }}
    MULT.RC.VS LR12 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; {{ split() }}
    {{ at('LR1',2*t+2) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ; INC LR1 1 ;;
    {{ at('LR1',2+4*t) }}
    LD.MULT R0 LR1 {{ cr.norm }} ;;
    {{ ve('ADD.FIRST') }} ;;
    {{ at('LR1',2*t) }}
    {% for j in range(2) %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ vv('LR0','SUB') }} ;;
    {{ vv('LR11','SUB') }} ; INC LR1 1 ;;
    {% endfor %}
    {{ store() }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ vv('LR12','ADD.FIRST') }} ; {{ store() }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ at('LR1',3+4*t) }}
    LD.MULT.CYCLIC LR1 {{ cr.norm }} LR0 ;;
    {{ vv('LR0','ADD.FIRST') }} ;;
    {{ rc('LR12','ADD') }} ;;
    {{ at('LR1',2*t+4) }}
    {{ split() }}
    {{ at('LR1',2*t+4) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    {{ at('LR13',255) }}
    INC LR13 129 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ; INC LR1 1 ;;

    {% for i in range(t) %}
    {{ at('LR1',2*i) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ; INC LR1 1 ;;
    {% for j in range(2) %}
    {{ at('LR1',2+j*t+i) }}
    LD.MULT R0 LR1 {{ cr.norm }} ;;
    {{ vv('LR0','ADD.FIRST' if j == 0 else 'ADD') }} ;;
    {{ vv('LR11','ADD') }} ;;
    {% endfor %}
    {{ at('LR1',2*t+2) }}
    {{ split() }}
    {% for j in range(2) %}
    DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ vv('LR12','ADD.FIRST' if j == 0 else 'ADD') }} ;;
    {{ vv('LR13','ADD') }} ;;
    {% endfor %}
    {% for j in range(2) %}
    {{ at('LR1',2+(2+j)*t+i) }}
    LD.MULT R0 LR1 {{ cr.norm }} ;;
    {{ ve('ADD') }} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    {% endfor %}
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
