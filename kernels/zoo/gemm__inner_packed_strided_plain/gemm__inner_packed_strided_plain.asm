{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qx = cr.qf_in1 ~ '.L' %}
{% set group0 = (2 * in0_d3 + 127) // 128 %}
{% set group1 = (in1_d0 + 127) // 128 %}
{% set head = in1_d2 % 128 %}
{% set fastcat = in1_d0 == 2 and head == 0 %}
{% set paired = group0 == 1 and in0_d2 % 2 == 0 and in0_d1 % 2 == 0 %}
{% set cached = paired and in0_d1 == 4 and head == 0 %}
{% macro store(ds, extra='') %}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {{ extra }} ;;
{% endmacro %}
{% macro load_weight() -%}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0
{%- endmacro %}
{% macro mac(src, first=false) -%}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load_weight() }}
{%- endmacro %}
{% macro gather(count, tag) %}
    SET LR12 CR0 ; SET LR1 CR0 ;;
    DEC LR12 1 ; INC LR1 {{ count - 1 }} ;;
{% if in1_d0 <= 128 %}
    LD.MULT R0 LR14 {{ cr.in1 }} ;;
{% endif %}
{{ tag }}_gather:
{% for step in range(8) %}
{% if in1_d0 > 128 %}
    LD.MULT R0 LR14 {{ cr.in1 }} ;;
{% endif %}
    MULT.EE LR13 CR1 0 LR0 {{ f }} {{ qx }} ; AGG.SUM.FIRST LR12 {{ cr.full }}.H ; INC LR12 1{% if in1_d0 > 128 %} ; INC LR14 {{ group1 }}{% endif %} ;;
{% if in1_d0 <= 128 %}
    INC LR13 {{ in1_d0 }} ;;
    BLT.S LR13 {{ cr.tail }}.H {{ tag }}_check_{{ step }} ;;
    SET LR13 LR11 ; INC LR14 1 ; BEQ LR12 LR1 {{ tag }}_done ;;
    LD.MULT R0 LR14 {{ cr.in1 }} ;;
{{ tag }}_check_{{ step }}:
{% endif %}
{% if not loop.last %}
    BEQ LR12 LR1 {{ tag }}_done ;;
{% else %}
    BLT.S LR12 LR1 {{ tag }}_gather ;;
{% endif %}
{% endfor %}
{{ tag }}_done:
{% endmacro %}
{% macro catpair(mode, tag) %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qx }} ; ACC.STRIDE 64 {{ mode }} off LR0 ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qx }} ; ACC.STRIDE 64 {{ mode }} off LR12 ; INC LR14 1 ; B {{ tag }}_store ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR11 CR0 ;;
batch:
    SET LR10 {{ cr.in0_d2 }} ; SET LR9 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{ cr.in0_d2 }} ;;
    SET LR13 LR11 ;;
{% if in1_d0 > 128 %}
    B batch_lane_check ;;
batch_lane:
    DEC LR13 128 ; INC LR14 1 ;;
batch_lane_check:
    BGE.S LR13 {{ cr.tail }}.H batch_lane ;;
{% endif %}
pixel:
{% if in1_d2 >= 128 %}
    SET LR6 {{ cr.counts }}.H ;;
prefix:
{% if fastcat %}
    SET LR12 CR1 ; LD.MULT R0 LR14 {{ cr.in1 }} ; BEQ LR11 CR0 prefix_even_load ;;
    INC LR12 1 ;;
    {{ catpair('on_inv', 'prefix') }}
prefix_even_load:
    INC LR12 1 ;;
prefix_even:
    {{ catpair('on', 'prefix') }}
prefix_store:
{% else %}
    {{ gather(128, 'prefix') }}
{% endif %}
    {{ store(f, '; DEC LR6 1 ; BNE LR6 CR1 prefix') }}
{% endif %}
{% if cached %}
    LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR2 LR8 CR1 ;;
    LD.MULT R1 LR2 {{ cr.in0 }} ;;
{% endif %}
    SET LR4 CR0 ; SET LR6 {{ cr.counts }}.L ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
tile:
{% if cached %}
    {{ mac('CR1', true) }} ; SET LR3 CR0 ; SET LR1 CR0 ;;
    DEC LR3 1 ; INC LR1 {{ 2 * in0_d3 - 2 }} ;;
cached_low:
    {{ mac('LR3') }} ; INC LR3 1 ; BLT.S LR3 LR1 cached_low ;;
    INC LR3 {{ 128 - 2 * in0_d3 }} ; INC LR1 128 ;;
cached_high:
    {{ mac('LR3') }} ; INC LR3 1 ; BLT.S LR3 LR1 cached_high ;;
    BNE LR6 CR1 cursor_saved ;;
    INC LR8 2 ;;
{% elif paired %}
    {{ mac('CR1', true) }} ; SET LR2 LR8 ; SET LR7 CR0 ;;
    INC LR7 {{ in0_d1 // 2 }} ; SET LR1 CR0 ;;
    {% if in0_d3 > 1 %}INC LR1 {{ 2 * in0_d3 - 2 }} ;;{% endif %}
{% for i in range(in0_d1 // 2 if in0_d1 <= 64 else 1) %}
pair_{{ i }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ; INC LR2 1 ;;
pair_lane_{{ i }}:
    {{ mac('LR3') }} ; INC LR3 1 ; BLT.S LR3 LR1 pair_lane_{{ i }} ;;
{% endfor %}
{% if in0_d1 > 64 %}    DEC LR7 1 ; BNE LR7 CR1 pair_0 ;;{% endif %}
    BNE LR6 CR1 cursor_saved ;;
    SET LR8 LR2 ;;
{% else %}
    {{ mac('CR1', true) }} ; SET LR2 LR8 ; SET LR7 CR0 ;;
    INC LR7 {{ in0_d1 - 1 }} ; SET LR12 LR15 ; SET LR3 LR9 ;;
    INC LR7 1 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR1 LR3 ;;
{% if group0 == 2 %}
    ADD LR1 LR2 CR1 ; LD.MULT R1 LR1 {{ cr.in0 }} ;;
    SET LR1 LR3 ;;
{% endif %}
{% if in0_d3 > 1 %}
    DEC LR3 1 {% if in0_d3 > 2 %}; INC LR1 {{ in0_d3 - 2 }}{% endif %} ;;
lane:
    {{ mac('LR3') }} ; INC LR3 1 ; BLT.S LR3 LR1 lane ;;
{% else %}
    {{ mac('LR3') }} ;;
{% endif %}
{# A merge view walks the stored tensor's flat items, not its channel planes. #}
{% if in0_d2 % 2 %}
    DEC LR12 1 ; BEQ LR12 CR1 plane_end ;;
{% endif %}
    SET LR1 CR0 ;;
    INC LR1 {{ in0_d3 }} ;;
    BGE.S LR3 LR1 next_group ;;
    SET LR3 LR1 ; B chunk_check ;;
{% if in0_d2 % 2 %}
plane_end:
    SET LR12 {{ cr.in0_d2 }} ;;
{% endif %}
next_group:
    SET LR3 CR0 ; INC LR2 {{ group0 }} ;;
chunk_check:
    DEC LR7 1 ; BNE LR7 CR1 chunk ;;
    BNE LR6 CR1 cursor_saved ;;
    SET LR8 LR2 ; SET LR9 LR3 ; SET LR15 LR12 ;;
{% endif %}
cursor_saved:
{% if head %}
    SET LR1 {{ cr.counts }}.L ;;
    BNE LR6 LR1 tile_store ;;
    {{ gather(head, 'join') }}
tile_store:
{% endif %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(f, '; B tile') }}
last_tile:
    {{ store(cr.tail ~ '.L', '; DEC LR10 1 ; BNE LR10 CR1 pixel') }}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.in0_d0 }} batch ;;
    HALT ;;
