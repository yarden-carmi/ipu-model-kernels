{% set pack = [1, 128 // in0_d3] | max %}
{% set groups = in0_d2 // pack %}
{% set rem = in0_d2 % pack %}
{% set chunks = (pack * in0_d3 + 127) // 128 %}
{% set pipelined = chunks <= 32 %}
{% set repeated = groups - (rem == 0) %}
{% macro load() -%}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{%- endmacro %}
{% macro row(ds, more, step='') %}
    {% if not pipelined %}{{ load() }}{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if pipelined and more %}; {{ load() | replace(';;', '') }}{% endif %} {{ step }} ;;
{% endmacro %}
{% macro group(height, tail_ds, tag, more, final_step='') %}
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
    {{ row(ds, more or offset + i + 1 < chunks, final_step if offset + i + 1 == chunks else '') }}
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
    {{ group(pack, cr.group_tail, 'group', true) }}
    INC LR5 1 ; BLT.S LR5 {{ lr.group_limit }} spatial_group ;;
{% else %}
{% for i in range(repeated) %}
    {{ group(pack, cr.group_tail, 'group', true) }}
{% endfor %}
{% endif %}
    {{ group(rem if rem else pack, cr.plane_tail if rem else cr.group_tail, 'plane' if rem else 'final', false, '; INC LR6 1') }}
    INC LR7 1 ; BLT.S LR6 {{ cr.channel_limit }} next_channel ;;
    HALT ;;
next_channel:
    BLT.S LR7 {{ cr.lane128 }} channel ;;
    B scale_row ;;
