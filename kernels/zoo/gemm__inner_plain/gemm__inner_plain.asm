{# Keep the seed's split weights, but reduce each K row straight into its
   destination lane. The short path keeps both weight planes in cyclic. #}
{% set chunks = (k + 127) // 128 %}
{% set pack = [1, 128 // out0_d0] | max %}
{% set full_groups = out0_d1 // pack %}
{% set last_items = out0_d1 % pack %}
{% set full_tiles = out0_d0 // 128 %}
{% set last_batches = out0_d0 % 128 %}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro dot(slot, extra='', first=false, tail=false) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR8 {{ cr.full ~ '.H' if tail else f }} {{ extra }} ;;
{% endmacro %}
{% macro bias_init() %}
{% if bias %}
    LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.wlo }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
{% endif %}
{% endmacro %}
{% macro batch_loop(id, count) %}
{% if chunks <= 2 and out0_d0 <= 8 %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% for b in range(out0_d0) %}
{% set next_batch = not loop.last %}
{% for c in range(chunks) %}
    {% set at_end = loop.last %}
    {% set step = '; ADD LR12 LR7 CR1' if not at_end else '' %}
    {{ dot('LR' ~ (2*c), step ~ (' ; INC LR8 1' if c == 0 else ''), not bias and c == 0, at_end) }}
    {% if not at_end %}
    {{ dot('LR' ~ (2*c + 1), '; LD.MULT R0 LR12 ' ~ cr.in0) }}
    {% else %}
    {{ dot('LR' ~ (2*c + 1), ('; ADD LR7 LR7 ' ~ cr.batch ~ ' ; LD.MULT R0 LR7 ' ~ cr.in0) if next_batch else '', false, true) }}
    {% endif %}
{% endfor %}
{% endfor %}
{% else %}
{% if count == 'tm1' %}
    SET LR11 CR0 ;;
    INC LR11 {{ last_batches - 1 }} ;;
{% else %}
    SET LR11 {{ cr[count] }} ;;
{% endif %}
{{ id }}_batch:
{% if chunks <= 2 %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% for c in range(chunks) %}
    {{ dot('LR' ~ (2*c), '; INC LR8 1' if c == 0 else '', not bias and c == 0, loop.last) }}
    {% if not loop.last %}
    {{ dot('LR' ~ (2*c + 1), '; ADD LR12 LR7 CR1 ; LD.MULT R0 LR12 ' ~ cr.in0) }}
    {% else %}
    {{ dot('LR' ~ (2*c + 1), '; ADD LR7 LR7 ' ~ cr.batch ~ ' ; DEC LR11 1 ; BNE LR11 CR0 ' ~ id ~ '_batch', false, true) }}
    {% endif %}
{% endfor %}
{% else %}
    SET LR12 LR7 ; ADD LR13 LR4 CR1 ; SET LR14 LR3 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; INC LR8 1 ;;
    LD.MULT R0 LR13 {{ cr.w }} ; INC LR12 1 ;;
{% if not bias %}
    {{ dot('LR0', '; LD.MULT R0 LR13 ' ~ cr.wlo, true) }}
    {{ dot('LR0', '; INC LR13 1 ; DEC LR14 1') }}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR13 {{ cr.w }} ; INC LR12 1 ;;
{% endif %}
{{ id }}_chunk:
    {{ dot('LR0', '; LD.MULT R0 LR13 ' ~ cr.wlo) }}
    {{ dot('LR0', '; INC LR13 1 ; BEQ LR14 CR0 ' ~ id ~ '_dot_done ; DEC LR14 1') }}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR13 {{ cr.w }} ; INC LR12 1 ; B {{ id }}_chunk ;;
{{ id }}_dot_done:
    ADD LR7 LR7 {{ cr.batch }} ; DEC LR11 1 ; BNE LR11 CR0 {{ id }}_batch ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro store(ds, extra='') %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 {{ extra }} ;;
{% endmacro %}
{% macro group(id, items, ds) %}
    {{ bias_init() }}
{% if items == 'tm1' %}
    SET LR8 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ last_items - 1 }} ; DEC LR8 1 ;;
{% else %}
    SET LR8 CR0 ; SET LR10 {{ cr[items] }} ;;
    DEC LR8 1 ;;
{% endif %}
{{ id }}_item:
    SET LR7 LR6 ; ADD LR6 LR6 {{ cr.width }} ;;
    {{ batch_loop(id, 'bm1') }}
    DEC LR10 1 ; BNE LR10 CR0 {{ id }}_item ;;
    {{ store(ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 {{ cr.nm1 }} ; DEC LR5 1 ;;
{% if chunks <= 2 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; INC LR3 128 ;;
    INC LR2 128 ; INC LR3 128 ;;
    INC LR3 128 ;;
{% endif %}
channel:
{% if chunks <= 2 %}
    ADD LR13 LR4 CR1 ; LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ;;
    LD.MULT.CYCLIC LR13 {{ cr.wlo }} LR1 ;;
{% if chunks == 2 %}
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.w }} LR2 ;;
    LD.MULT.CYCLIC LR13 {{ cr.wlo }} LR3 ;;
{% endif %}
{% endif %}
    SET LR6 CR0 ; SET LR9 {{ cr.gm1 }} ;;
{% if out0_d0 <= 128 %}
{% if full_groups %}
full_group:
    {{ group('full', 'pm1', cr.store_ds ~ '.L') }}
    DEC LR9 1 ; BNE LR9 CR0 full_group ;;
{% endif %}
{% if last_items %}
    {{ group('tail', 'tm1', cr.store_ds ~ '.H') }}
{% endif %}
{% else %}
item:
    SET LR7 LR6 ; SET LR10 {{ cr.pm1 }} ;;
tile:
    {{ bias_init() }}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    {{ batch_loop('full', 'bm1') }}
    {{ store(f, '; DEC LR10 1 ; BNE LR10 CR0 tile') }}
{% if last_batches %}
    {{ bias_init() }}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    {{ batch_loop('tail', 'tm1') }}
    {{ store(cr.store_ds ~ '.H') }}
{% endif %}
    ADD LR6 LR6 {{ cr.width }} ; DEC LR9 1 ; BNE LR9 CR0 item ;;
{% endif %}
    INC LR4 {{ chunks + 1 }} ; DEC LR15 1 ; BNE LR15 CR0 channel ;;
    HALT ;;
