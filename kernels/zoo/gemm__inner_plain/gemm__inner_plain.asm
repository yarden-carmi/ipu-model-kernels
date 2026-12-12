{% set chunks = (s0_k + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set slots = ['LR0', 'LR1', 'LR11', 'LR12'] %}
{% macro dot(count, next, branch='') %}
{% for j in range(count) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR3 {{ full }}{% if j == 0 %} ; INC LR3 1{% endif %}{% if not loop.last or next %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% endif %}{% if loop.last %}{{ branch }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro group(count, tag, more=false) %}
{{ tag }}:
{% for j in range(count) %}
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} {{ slots[j] }}{% if loop.first %} ; SET LR3 CR0 ; SET LR14 LR13{% endif %} ;;
{% endfor %}
    DEC LR3 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ; BEQ LR14 CR0 {{ tag }}_last ;;
{{ tag }}_channel:
    {{ dot(count, true, ' ; DEC LR14 1 ; BNE LR14 CR1 ' ~ tag ~ '_channel') }}
{{ tag }}_last:
    {{ dot(count, false, (' ; DEC LR9 1 ; BNE LR9 CR1 ' ~ tag) if more else '') }}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; DEC LR5 1 ; SET LR8 CR0 ;;
    ADD LR11 LR1 LR1 ; SET LR10 {{ cr.s0_m }} ; DEC LR8 1 ;;
    ADD LR12 LR11 LR1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qr }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR13 CR0 ; BNE LR6 CR1 full_tile ;;
    INC LR13 {{ (s0_n - 1) % 128 + 1 }} ; B tile_ready ;;
full_tile:
    INC LR13 128 ;;
tile_ready:
    DEC LR13 1{% if chunks >= 4 %} ; SET LR9 CR0{% endif %} ;;
{% if chunks >= 4 %}
    INC LR9 {{ chunks // 4 }} ;;
    {{ group(4, 'full_group', chunks >= 8) }}
{% endif %}
{% if chunks % 4 %}
    {{ group(chunks % 4, 'tail_group') }}
{% endif %}
    BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }}
    DEC LR6 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
