{% set full = cr.full ~ '.L' %}
{% set q = cr.full ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set one = cr.one ~ '.L' %}
{% macro scalar(op='ADD', fmt=q, src='CR1') -%}
MULT.VE LR0 {{ src }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro store(ptr, ds=full, fn='identity') -%}
ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }}
{%- endmacro %}
{% macro encode(ptr, pieces, ds=full) %}
    {{ store(ptr, ds) }} ;;
{% for i in range(pieces - 1) %}
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    {{ scalar('SUB') }} ; INC {{ ptr }} 1 ; {{ store(ptr, ds) }} ;;
{% endfor %}
{% endmacro %}
{% macro weights(src, bias=false, tail='') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if bias %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if not bias %} ; INC LR3 1{% endif %}{{ tail }} ;;
{% endmacro %}
{% macro reduce(op, slot='LR0', src='CR1') -%}
MULT.RC.VE {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM{{ op }} LR0 {{ full }}
{%- endmacro %}
{% macro average(dst, epsilon=false) %}
    SET LR1 CR0 ;;
    {{ encode('LR1',3,one) }}
    SET LR2 CR0 ;;
{% for i in range(3) %}
    SET LR1 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.norm }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR2 1 ;;
{% for j in range(3) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{% endfor %}
{% if epsilon %}
    LD.MULT R0 LR2 {{ cr.norm }} ;;
    SET LR1 CR0 ;;
    {{ scalar() }} ; INC LR1 {{ dst }} ; {{ store('LR1', full, 'rsqrt') }} ;;
    INC LR1 8 ;;
    {{ encode('LR1',2) }}
{% else %}
    SET LR1 CR0 ;;
    INC LR1 {{ dst }} ;;
    {{ encode('LR1',3) }}
{% endif %}
{% endmacro %}
{% macro vector(slot, src='R0', op='ADD') -%}
MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{%- endmacro %}
{# Refine the LUT seed: y <- y * (1.5 - v * y * (y/2)). #}
{% macro refine(pieces) %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 8 ; INC LR2 4 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.norm }} ;;
    {{ vector('LR0','R0','ADD.FIRST') }}{% if pieces == 2 %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %} ;;
{% if pieces == 2 %}
    {{ vector('LR0') }} ;;
{% endif %}
    SET LR1 CR0 ;;
    INC LR1 20 ;;
    {{ encode('LR1',pieces) }}
    {% if pieces > 1 %}DEC LR1 1 ; {% endif %}SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    INC LR2 8 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
{% for i in range(pieces) %}
{% for j in range(pieces) %}
    {{ vector('LR0','R0','ADD.FIRST' if i == 0 and j == 0 else 'ADD') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif i + 1 < pieces %} ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 22 ;;
    {{ encode('LR1',2) }}
    DEC LR1 1 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    INC LR2 5 ; LD.MULT R0 LR2 {{ cr.norm }} ;;
    {{ scalar('ADD.FIRST') }} ; INC LR2 11 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ vector('LR0','R0','SUB') }} ; INC LR2 1 ; LD.MULT R1 LR2 {{ cr.tmp }} ;;
    {{ vector('LR0','R1','SUB') }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {{ vector('LR0','R0','SUB') }} ;;
    {{ vector('LR0','R1','SUB') }} ; SET LR1 CR0 ;;
    INC LR1 24 ;;
    {{ encode('LR1',2) }}
    DEC LR1 1 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    INC LR2 8 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
{% for i in range(pieces) %}
    {{ vector('LR0','R0','ADD.FIRST' if loop.first else 'ADD') }} ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    {{ vector('LR0','R1') }}{% if not loop.last %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ; DEC LR1 1{% endif %} ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 8 ;;
    {{ encode('LR1',2) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR8 CR0 ; SET LR15 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR13{% if not loop.first %} ; INC LR13 1{% endif %} ;;
{% endfor %}
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR5 LR15 ;;
    SET LR11 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    INC LR11 32 ;;
tile:
    SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ;;
    {{ weights('CR1', true) }}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    {{ weights('LR3', false, ' ; BLT.S LR3 ' ~ cr.last_lane ~ ' lane') }}
    INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 chunk ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    {{ scalar('ADD',qr) }} ; INC LR5 1 ;;
    {{ encode('LR11',2) }}
    INC LR11 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    SET LR8 LR2 ; SET LR11 CR0 ;;
    {{ scalar('ADD.FIRST',q,'CR0') }} ; INC LR11 32 ;;
sum:
{% for i in range(2) %}
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    {{ reduce('') }} ; INC LR11 1 ;;
{% endfor %}
    BLT.S LR11 LR12 sum ;;
    {{ average(4) }}
    SET LR11 CR0 ;;
    INC LR11 32 ;;
center:
    LD.MULT R0 LR11 {{ cr.tmp }} ; SET LR2 LR11 ;;
    {{ scalar('ADD.FIRST') }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ; SET LR1 CR0 ;;
    {{ scalar() }} ; INC LR1 4 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{% for i in range(3) %}
    {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    {{ encode('LR11',2) }}
    INC LR11 1 ;;
    BLT.S LR11 LR12 center ;;
    SET LR11 CR0 ;;
    {{ scalar('ADD.FIRST',q,'CR0') }} ; INC LR11 32 ;;
variance:
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
{% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.last %} ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR11 1 ;;
    BLT.S LR11 LR12 variance ;;
    {{ average(8,true) }}
    {{ refine(1) }}

    SET LR10 CR0 ; SET LR11 CR0 ; SET LR3 CR0 ;;
    INC LR10 128 ; INC LR11 32 ; SET LR4 CR0 ;;
    INC LR3 128 ; INC LR4 6 ;;
    INC LR3 128 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR10 ;;
affine:
    LD.MULT R0 LR4 {{ cr.norm }} ;;
{% for i in range(3) %}
    {{ vector('LR10','R0','ADD.FIRST' if loop.first else 'ADD') }} ;;
    {{ vector('LR3') }}{% if not loop.last %} ; LD.MULT R0 LR4 {{ cr.norm }}{% endif %} ; INC LR4 1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 10 ;;
    {{ encode('LR1',2) }}
    DEC LR1 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
{% for i in range(2) %}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {{ vector('LR0','R0','ADD.FIRST' if loop.first else 'ADD') }}{% if loop.first %} ; INC LR11 1 ; LD.MULT R1 LR11 {{ cr.tmp }}{% endif %} ; INC LR1 1 ;;
    {{ vector('LR0','R1') }} ;;
{% endfor %}
    LD.MULT R0 LR4 {{ cr.norm }} ;;
{% for i in range(3) %}
    {{ scalar() }}{% if not loop.last %} ; LD.MULT R0 LR4 {{ cr.norm }}{% endif %} ; INC LR4 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR15 ; INC LR11 1 ;;
    INC LR15 1 ; BLT.S LR11 LR12 affine ;;
    DEC LR14 1 ; BNE LR14 CR1 row ;;
    HALT ;;
