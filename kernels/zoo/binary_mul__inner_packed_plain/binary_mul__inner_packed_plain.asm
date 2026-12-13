{% set group_rows = (9 * in0_d3 + 127) // 128 %}
{% set last_rows = (((in0_d2 - 1) % 9 + 1) * in0_d3 + 127) // 128 %}
{% set groups = (in0_d2 - 1) // 9 %}
{% set unroll = groups <= 32 and groups * group_rows + last_rows <= 115 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_c1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro rows(count, tail_ds, branch='', preloaded=false, more=false) %}
    {% if not preloaded %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; {% if branch %}INC LR7 1 ; {% endif %};;
    {% endif %}
    {% for row in range(count) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {% if not loop.last or more %}LD.MULT R0 LR4 {{ cr.in0 }} ; {% endif %};;
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; INC LR5 1 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail_ds if loop.last else full }} {{ qo }} {{ cr.out0 }} LR5 {% if loop.last and branch %}; {{ branch }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR1 128 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    ADD LR2 LR1 LR1 ;;
    ADD LR3 LR2 LR1 ;;
    DEC LR5 1 ;;
batch:
    SET LR6 CR0 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
{% if unroll %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {% for group in range(groups) %}
    {{ rows(group_rows, cr.group_ds ~ '.L', preloaded=true, more=true) }}
    {% endfor %}
{% elif groups %}
group:
    {{ rows(group_rows, cr.group_ds ~ '.L', 'BLT.S LR7 ' ~ cr.groups ~ ' group') }}
{% endif %}
    {{ rows(last_rows, cr.last_ds ~ '.L', preloaded=unroll) }}
{% if group_rows > last_rows %}
    INC LR4 {{ group_rows - last_rows }} ;;
    {% for row in range(group_rows - last_rows) %}
    INC LR5 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qo }} {{ cr.out0 }} LR5 ;;
    {% endfor %}
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} channel ;;
    INC LR8 1 ;;
    BLT.S LR8 LR15 batch ;;
    HALT ;;
