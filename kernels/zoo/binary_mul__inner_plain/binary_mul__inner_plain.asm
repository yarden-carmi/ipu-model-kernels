{% if broadcast == 'none' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
none_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1 ; BLT.S LR1 {{ lr.none_limit }} none_loop ;;
    HALT ;;
{% else %}
{% set groups = in0_d2 %}
{% set rem = 0 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set pipelined = chunks <= 32 %}
{% set repeated = groups - (rem == 0) %}
{% macro load() -%}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{%- endmacro %}
{% macro row(ds, more, step='') %}
    {% if not pipelined %}{{ load() }}{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if pipelined and more %}; {{ load() | replace(';;', '') }}{% endif %} {{ step }} ;;
{% endmacro %}
{% macro group(height, tail_ds, tag, more) %}
{% set active = height * in0_d3 %}
{% set full_rows = active // 128 %}
{% set used = (active + 127) // 128 %}
{% set zeros = chunks - used %}
{% for count, ds, suffix, limit in [(full_rows, cr.full, 'full', cr.plane_full if tag == 'plane' else cr.group_full), (active % 128 != 0, tail_ds, 'tail', cr.full), (zeros, cr.zero, 'zero', lr.zero_limit)] %}
{% if count > 32 %}
    SET LR9 CR0 ;;
{{ tag }}_{{ suffix }}:
    {{ row(ds, false, '; INC LR9 1 ; BLT.S LR9 ' ~ limit ~ ' ' ~ tag ~ '_' ~ suffix) }}
{% else %}
{% for i in range(count | int) %}
    {% set offset = 0 if suffix == 'full' else (full_rows if suffix == 'tail' else used) %}
    {{ row(ds, more or offset + i + 1 < chunks, '; INC LR6 1 ; BLT.S LR6 ' ~ cr.channel_limit ~ ' next_channel' if tag == 'final' and offset + i + 1 == chunks else '') }}
{% endfor %}
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ;;
    DEC LR3 1 ; DEC LR1 1 ; DEC LR2 1 ;;
scale_row:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; SET LR7 CR0 ;;
channel:
{% if pipelined %}{{ load() }}{% endif %}
{% if repeated * chunks > 32 %}
    SET LR5 CR0 ;;
spatial_group:
    {{ group(1, cr.group_tail, 'group', true) }}
    INC LR5 1 ; BLT.S LR5 {{ lr.group_limit }} spatial_group ;;
{% else %}
{% for i in range(repeated) %}
    {{ group(1, cr.group_tail, 'group', true) }}
{% endfor %}
{% endif %}
    {{ group(1, cr.group_tail, 'final', false) }}
    HALT ;;
next_channel:
    B scale_row ;;
{% endif %}
