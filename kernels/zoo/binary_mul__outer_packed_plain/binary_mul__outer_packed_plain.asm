{% set full = cr.active ~ '.H' %}
{% set tail = cr.active ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_c1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set rows = (in0_d2 + 31) // 32 %}
{% set nfull = in0_d2 // 32 %}
{% set groups = in0_d3 // 4 %}
{% set unroll = groups <= 32 and groups * rows <= 120 %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR11
{%- endmacro %}
{% macro affine(ds, more=false, control='', count_group=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR9 1 {% if count_group %}; INC LR7 1{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; {% if more %}LD.MULT R0 LR9 {{ cr.in0 }}{% endif %} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; {{ store(ds) }} ; INC LR11 1 ; {{ control }} ;;
{% endmacro %}
{% macro packed_group(prefetch, branch='') %}
    {% for i in range(rows) %}
        {{ affine(tail if loop.last and in0_d2 % 32 else full, not loop.last or prefetch, branch if loop.last else '', prefetch and loop.last) }}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR9 CR0 ; DEC LR11 1 ;;
    SET LR3 LR2 ;;
    INC LR3 128 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR7 {{ 'CR1' if rows <= 32 else 'CR0' }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
{% if unroll %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    {% for g in range(groups) %}
    {{ packed_group(not loop.last) }}
    {% endfor %}
{% elif rows <= 32 %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; BEQ {{ cr.groups }} CR1 last_group ;;
group:
    {{ packed_group(true, 'BLT.S LR7 ' ~ cr.groups ~ ' group') }}
last_group:
    {{ packed_group(false) }}
{% else %}
group:
    LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR7 1 ;;
{% if nfull > 1 %}
    SET LR8 {{ cr.full_rows }} ; DEC LR8 1 ;;
full_row:
    {{ affine(full, true, 'DEC LR8 1 ; BNE LR8 CR0 full_row') }}
{% endif %}
    {{ affine(full, in0_d2 % 32 != 0, 'BLT.S LR7 ' ~ cr.groups ~ ' group' if in0_d2 % 32 == 0 else '') }}
{% if in0_d2 % 32 != 0 %}
    {{ affine(tail, false, 'BLT.S LR7 ' ~ cr.groups ~ ' group') }}
{% endif %}
{% endif %}
    INC LR6 1 ; BEQ LR6 {{ cr.in0_d1 }} wrap ;;
    BLT.S LR9 {{ cr.total_rows }} channel ;;
    HALT ;;
wrap:
    SET LR6 CR0 ; BLT.S LR9 {{ cr.total_rows }} channel ;;
    HALT ;;
