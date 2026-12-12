{# Reduce each K chunk directly into the lane for its output position. #}
{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro load_input(ra) %}
    LD.MULT {{ ra }} LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1
{%- endmacro %}
{% macro load_weight(slot) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro initialize() %}
{% if bias %}
    SET LR6 LR14 ; SET LR2 CR0 ; LD.MULT R1 LR14 {{ cr.b }} ;;
{% for p in range(2) %}
    MULT.VE {{ 'LR0' if p % 2 else 'LR1' }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if p == 0 %}.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ;;
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% set c = (in0_d2 + 127) // 128 %}
{% set slots = ['LR0', 'LR1', 'LR8', 'LR15'] %}
{% set singleton = out0_d1 > 128 and out0_d1 % 128 == 1 %}
{% set split = singleton or out0_d1 % 128 == 0 %}
{% macro resident_tile(name, ds, tail=false, final=false, prefetch=false) %}
{{ name }}_tile:
    {% if bias %}MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% else %}MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endif %} ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; SET LR2 LR6{% if not tail %} ; SUB LR13 LR13 LR1{% endif %} ;;
{% if not tail or out0_d1 % 128 != 1 %}
{{ name }}_position:
    {{ resident_dot(name, ds, tail, false, final, prefetch) }}
{% endif %}
    {{ resident_dot(name, ds, tail, true, final, prefetch) }}
{% endmacro %}
{% macro resident_dot(name, ds, tail, drain, final, prefetch) %}
{% for j in range(c) %}
    {{ product(slots[j], 'R0') }}{% if j == 0 %} ; INC LR2 1{% endif %}{% if j < c - 1 or not drain or prefetch %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %}{% if j == c - 1 %}{% if drain %} ; {{ store(ds) | trim | replace(';;', '') }}{% if final %} ; ADD LR10 LR3 CR1 ; BNE LR11 CR0 resident_feature{% elif not tail and not prefetch %} ; BGE.S LR13 {{ 'LR8' if split else 'LR1' }} {{ name }}_tile{% endif %}{% else %} ; BLT.S LR2 LR12 {{ name }}_position{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if out0_d1 == 64 and c == 2 and n % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    ADD LR8 LR1 LR1 ; DEC LR7 1 ; DEC LR5 1 ;;
    ADD LR15 LR8 LR1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
reuse_batch:
    SET LR4 LR6 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 LR6 ;;
reuse_pair:
    {% if bias %}LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;{% endif %} SET LR3 LR5 ; SET LR2 LR6 ;;
    {% if bias %}MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% else %}MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endif %} ; ACC.ADD.FIRST ; SET LR13 LR6 ;;
    INC LR13 64 ; SET LR12 CR0 ;;
    INC LR12 126 ;;
{% for slot in slots %}
    {{ load_weight(slot) }} ;;
{% endfor %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
reuse_position:
    {{ product('LR0', 'R0') }} ; INC LR2 1 ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR13 {{ cr.full }}.L ; INC LR13 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    {{ product('LR1', 'R0') }} ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR13 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR13 LR12 reuse_position ;;
    {{ product('LR0', 'R0') }} ; INC LR2 1 ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR13 {{ cr.full }}.L ; INC LR13 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    {{ product('LR1', 'R0') }} ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR13 {{ cr.full }}.L ;;
    {{ store(cr.full) }}
    DEC LR11 2 ;;
    BNE LR11 CR0 reuse_pair ;;
    SET LR5 LR3 ; DEC LR9 1 ;;
    BNE LR9 CR0 reuse_batch ;;
    HALT ;;
{% elif out0_d1 == 64 and 3 <= c <= 4 and not bias and n % 2 == 0 %}
{# Each feature keeps all its K chunks resident. The last chunk of a
   position prefetches the first chunk of the next position. #}
{% macro packed_dot(drain, feature) %}
{% for j in range(c) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if j == 0 %}.FIRST{% endif %} LR2 {{ cr.full }}.L{% if j == 0 %} ; INC LR2 1{% endif %}{% if not drain or not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %}{% if loop.last %}{% if not drain %} ; BLT.S LR2 LR12 stream_position{{ feature }}{% elif feature == 1 %} ; {{ store(cr.full) | trim | replace(';;', '') }} ; BNE LR11 CR0 stream_pair{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    ADD LR8 LR1 LR1 ; DEC LR7 1 ; DEC LR5 1 ;;
    ADD LR15 LR8 LR1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
stream_batch:
    SET LR4 LR6 ; SET LR11 {{ cr.out0_d2 }} ;;
stream_pair:
{% for feature in range(2) %}
    {{ load_weight(slots[0]) }} ; SET LR3 LR5 ; SET LR12 LR6 ;;
    {{ load_weight(slots[1]) }} ; SET LR2 LR6 ; INC LR12 {{ 63 + 64 * feature }} ;;
{% for j in range(2, c) %}
    {{ load_weight(slots[j]) }}{% if loop.last and feature == 0 %} ; DEC LR11 2{% endif %} ;;
{% endfor %}
{% if feature == 1 %}
    INC LR2 64 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% else %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% endif %}
stream_position{{ feature }}:
    {{ packed_dot(false, feature) }}
    {{ packed_dot(true, feature) }}
{% endfor %}
    SET LR5 LR3 ; DEC LR9 1 ; BNE LR9 CR1 stream_batch ;;
    HALT ;;
{% elif out0_d1 == 64 and 2 <= c <= 4 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    DEC LR7 1 ;;
    ADD LR8 LR1 LR1 ; SET LR6 CR0 ; DEC LR5 1 ;;
    ADD LR15 LR8 LR1 ;;
    DEC LR6 1 ;;
packed_batch:
    SET LR4 LR6 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 LR6 ;;
packed_pair:
    {% if bias %}LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;{% endif %} SET LR3 LR5 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    {% if bias %}MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% else %}MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endif %} ; ACC.ADD.FIRST ;;
packed_feature:
{% for j in range(c) %}
    {{ load_weight(slots[j]) }} ;;
{% endfor %}
    SET LR12 LR2 ;;
    INC LR12 64 ;;
packed_position:
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% for j in range(c) %}
    {{ product(slots[j], 'R0') }}{% if j == 0 %} ; INC LR2 1{% endif %}{% if j < c - 1 %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% else %} ; BLT.S LR2 LR12 packed_position{% endif %} ;;
{% endfor %}
    DEC LR11 1 ;;
    BEQ LR11 CR0 packed_store ;;
    ADD LR13 LR2 CR1 ; SET LR10 LR3 ; SET LR3 LR5 ;;
    BNE LR13 LR1 packed_feature ;;
packed_store:
    {{ store(cr.full) }}
    BNE LR11 CR0 packed_pair ;;
    SET LR5 LR10 ; DEC LR9 1 ;;
    BNE LR9 CR0 packed_batch ;;
    HALT ;;
{% elif 2 <= c <= 4 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 128 ; DEC LR6 1 ; SET LR5 CR0 ;;
    ADD LR8 LR1 LR1 ; SET LR7 LR6 ; SET LR9 {{ cr.out0_d0 }} ;;
    ADD LR15 LR8 LR1 ;;
resident_batch:
    SET LR4 LR6 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 LR6 ;;
resident_feature:
    {% if bias %}LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;{% endif %} SET LR3 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
{% for j in range(c) %}
    {{ load_weight(slots[j]) }}{% if j == 0 %} ; SET LR12 LR1 ; DEC LR3 1{% elif j == 1 %} ; DEC LR12 2 ; DEC LR11 1{% endif %} ;;
{% endfor %}
{% if out0_d1 >= (256 if split else 128) %}
    {{ resident_tile('full', cr.full) }}
{% endif %}
{% if split %}
    {{ resident_tile('last_full', cr.full, final=not singleton, prefetch=singleton) }}
{% endif %}
{% if singleton %}
{% for j in range(c) %}
    {{ product(slots[j], 'R0') | replace('AGG.SUM LR2', 'AGG.SUM.FIRST LR0' if j == 0 else 'AGG.SUM LR0') }}{% if j < c-1 %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% elif not bias %} ; {{ store(cr.tail) | trim | replace(';;', '') }} ; ADD LR10 LR3 CR1 ; BNE LR11 CR0 resident_feature{% endif %} ;;
{% endfor %}
{% if bias %}
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ store(cr.tail) | trim | replace(';;', '') }} ; ADD LR10 LR3 CR1 ; BNE LR11 CR0 resident_feature ;;
{% endif %}
{% elif out0_d1 % 128 %}
    SET LR12 {{ cr.tail_count }} ;;
    DEC LR12 2 ;;
    {{ resident_tile('short', cr.tail, true, true) }}
{% endif %}
    SET LR5 LR10 ; DEC LR9 1 ;;
    BNE LR9 CR0 resident_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    DEC LR7 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
tile:
    {{ initialize() }}
position:
    {# Loads pre-increment their row address; LR10 already holds the predecessor. #}
    SUB LR3 LR12 CR1 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
    {{ load_input('R0') }} ;;
{% for i in range(2) %}
chunk{{ i }}:
    {{ load_weight('LR0') }} ;;
    {{ product('LR0', 'R' ~ i) }} ; {{ load_weight('LR1') }} ; BEQ LR8 CR0 last_chunk{{ i }} ;;
    {{ product('LR1', 'R' ~ i) }} ; {{ load_input('R' ~ (1-i)) }}{% if i %} ; B chunk0{% endif %} ;;
{% endfor %}
{% for i in range(2) %}
last_chunk{{ i }}:
    {{ product('LR1', 'R' ~ i) }}{% if not i %} ; B finish_position{% endif %} ;;
{% endfor %}
finish_position:
    ADD LR12 LR12 {{ cr.chunks }} ; DEC LR13 1 ; INC LR2 1 ;;
    BEQ LR13 CR0 last_tile ;;
    BLT.S LR2 LR1 position ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR14 2 ;;
    BNE LR11 CR0 feature ;;
    SET LR5 LR12 ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;

{% endif %}
