{% set chunks = (k + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% if chunks == 6 and (4 <= out0_d1 <= 128 or out0_d1 % 128 == 0) and bias %}
{# Three chunk-start input rows stay resident across the feature sweep.
   Alternate the two endpoint chunks so their final input also survives
   the feature boundary. The first chunk runs backwards from that row. #}
{% set cache = {1: 'LR1', 2: 'LR8', 3: 'LR15'} %}
{% set tiles = (out0_d1 + 127) // 128 %}
{% macro delta(reg, value) -%}
    {% if value > 0 %}INC {{ reg }} {{ value }}{% elif value < 0 %}DEC {{ reg }} {{ -value }}{% endif %}
{%- endmacro %}
{% macro compact_dot(slot) -%}
    MULT.RC.VV {{ slot }} R1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR2 {{ full }}
{%- endmacro %}
{% macro compact_feature(name, order, next_name) %}
{{ name }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 {{ chunks }} ; LD.MULT R1 LR4 {{ cr.w }} ; ADD LR3 LR14 {{ cr.span_limit }}.L ; DEC LR11 1 ;;
{% for c in order %}
{% set label = name ~ '_pos_' ~ c %}
{% if loop.first %}
    {{ compact_dot('LR0') }} ; SET LR2 LR6 ; SUB LR3 LR3 {{ cr.istep }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{{ label }}:
    {{ compact_dot('LR0') }} ; DEC LR2 1 ; SUB LR3 LR3 {{ cr.istep }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S {{ cr.span_limit }}.H LR2 {{ label }} ;;
    {{ compact_dot('LR0') }} ; DEC LR2 1 ; {{ delta('LR4', order[1] - c) }} ; {{ delta('LR14', order[1] - c) }} ; LD.MULT R1 LR4 {{ cr.w }} ;;
{% else %}
{% if c not in cache %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
{% endif %}
    {{ compact_dot(cache.get(c, 'LR0')) }} ; SET LR2 CR0 ; ADD LR3 LR14 {{ cr.istep }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{{ label }}:
    {{ compact_dot('LR0') }} ; INC LR2 1 ; ADD LR3 LR3 {{ cr.istep }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR2 LR12 {{ label }} ;;
{% if not loop.last %}
{% set d = order[loop.index] - c %}
    {{ compact_dot('LR0') }} ; INC LR2 1 ; {{ delta('LR4', d) }} ; {{ delta('LR14', d) }} ; LD.MULT R1 LR4 {{ cr.w }} ;;
{% else %}
    {{ compact_dot('LR0') }} ; INC LR2 1 ; INC LR7 {{ tiles }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.b }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BNE LR11 CR0 {{ next_name }} ;;
    B compact_last ;;
{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.in0_d0 }} ;;
    ADD LR8 LR1 LR1 ; DEC LR7 {{ tiles }} ; SET LR6 CR0 ;;
    ADD LR15 LR8 LR1 ; INC LR6 {{ [out0_d1, 128] | min - 1 }} ;;
    SUB LR12 LR6 CR1 ;;
    DEC LR12 1 ;;
compact_batch:
    SET LR13 CR0 ;;
    INC LR13 {{ tiles }} ;;
compact_tile:
    SET LR14 LR5 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    ADD LR3 LR5 {{ cr.span_limit }}.L ; DEC LR4 {{ chunks }} ; SET LR11 {{ cr.n }} ; LD.MULT R0 LR10 {{ cr.b }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR14 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR1 ;;
    INC LR14 1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR8 ;;
    INC LR14 1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR15 ;;
    SET LR14 LR5 ;;
    {{ compact_feature('compact_a', [0, 1, 2, 3, 4, 5], 'compact_b') }}
    {{ compact_feature('compact_b', [5, 1, 2, 3, 4, 0], 'compact_a') }}
compact_last:
    ADD LR5 LR5 {{ cr.span_limit }}.L ; DEC LR13 1 ;;
    ADD LR5 LR5 {{ cr.istep }} ; BEQ LR13 CR0 compact_next_batch ;;
    SUB LR7 LR7 {{ cr.rewind }} ; B compact_tile ;;
compact_next_batch:
    DEC LR7 {{ tiles - 1 }} ; DEC LR9 1 ;;
    BNE LR9 CR0 compact_batch ;;
    HALT ;;
{% elif k > 512 %}
{# Stream one K chunk across an output tile with its weight row resident. #}
{% macro product(slot) -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR2 {{ full }}
{%- endmacro %}
{% macro wide_tile(name, ds, rows, repeat=false) %}
{{ name }}_tile:
{% if bias %}
    SET LR6 LR14 ; SET LR4 LR10 ; SET LR15 LR12 ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.b }} ; SET LR8 CR0 ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
{% else %}
    SET LR4 LR10 ; SET LR15 LR12 ; SET LR8 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
{% endif %}
    INC LR6 {{ rows - 3 if rows >= 3 else 0 }} ; INC LR8 {{ chunks }} ;;
    {% if rows == 2 %}DEC LR6 1 ;;{% endif %}
{{ name }}_chunk:
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 LR15 ; SET LR2 CR0 ;;
    DEC LR8 1 ;;
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR15 1 ; DEC LR2 1 ;;
{% if rows > 1 %}
{{ name }}_position:
    {{ product('LR0') }} ; INC LR2 1 ; ADD LR3 LR3 {{ cr.istep }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 LR6 {{ name }}_position ;;
{% endif %}
    {{ product('LR0') }} ; INC LR2 1 ; BNE LR8 CR0 {{ name }}_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR12 LR3 {{ cr.istep }} ;;
    DEC LR12 {{ chunks }}{% if repeat %} ; DEC LR13 128{% endif %} ;;
{% if repeat %}
    BLT.S LR1 LR13 {{ name }}_tile ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; DEC LR5 1 ; SET LR9 {{ cr.in0_d0 }} ;;
    SET LR7 LR5 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.n }} ; SET LR14 CR0 ;;
    DEC LR10 1 ; DEC LR14 1 ; DEC LR9 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.in0_d1 }} ; DEC LR11 1 ;;
{% if out0_d1 > 128 %}
    {{ wide_tile('full', cr.full, 128, true) }}
{% endif %}
    {{ wide_tile('tail', cr.tail, (out0_d1 - 1) % 128 + 1) }}
    SET LR10 LR4 ; INC LR14 1 ; BNE LR11 CR0 feature ;;
    SET LR5 LR12 ; BNE LR9 CR0 batch ;;
    HALT ;;
{% else %}
{% macro load_weight(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% macro dot(next) %}
{% for j in range(chunks) %}
    MULT.RC.VV LR{{ j }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR6 {{ full }}{% if j == 0 %} ; INC LR6 1{% endif %}{% if next or not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %}{% if next and loop.last %} ; BLT.S LR6 LR13 position{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if in0_d0 == 1 and in0_d1 == 1 %}
    # Use the K axis for each dot, keeping every input chunk resident.
{% for j in range(chunks) %}
    SET LR{{ j }} {{ 'LR' ~ (j - 1) if j else 'CR0' }} ; SET LR5 CR0 ;;
    INC LR{{ j }} {{ 128 if j else 0 }} ; INC LR5 {{ j }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR{{ j }} ;;
{% endfor %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR4 CR0 ;;
    DEC LR7 1 ; DEC LR4 1 ; SET LR9 {{ cr.n }} ;;
single_feature:
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.w }} ;;
{% for j in range(chunks) %}
    MULT.RC.VV LR{{ j }} R{{ (j + 1) % 2 }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR6 {{ full }}{% if not loop.last %} ; INC LR4 1 ; LD.MULT R{{ j % 2 }} LR4 {{ cr.w }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 single_feature ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 {{ cr.in0_d0 }} ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    ADD LR2 LR1 LR1 ; SET LR11 CR0 ;;
    ADD LR3 LR2 LR1 ; DEC LR7 1 ; DEC LR10 1 ;;
batch:
    SET LR9 {{ cr.n }} ; SET LR4 CR0 ;;
feature:
    SET LR5 LR10 ; SET LR12 {{ cr.in0_d1 }} ; SET LR11 LR4 ;;
{% for j in range(chunks) %}
    {{ load_weight('LR' ~ j) }} ;;
{% endfor %}
    INC LR4 1 ;;
tile:
    SET LR13 LR1 ; SET LR6 CR0 ; BGE.S LR12 LR1 init ;;
    SET LR13 LR12 ;;
init:
    LD.MULT R1 LR11 {{ cr.w }} ; SUB LR12 LR12 LR13 ; DEC LR13 1 ; DEC LR6 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR13 {{ 2 if chunks == 1 else 1 }} ; BEQ LR13 CR0 drain ;;
position:
    {{ dot(true) }}
drain:
    {{ dot(false) }}
    BEQ LR12 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    DEC LR9 1 ; BNE LR9 CR1 feature ;;
    SET LR10 LR5 ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
{% endif %}
{% endif %}
