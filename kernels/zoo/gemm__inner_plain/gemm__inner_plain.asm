{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro step(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load() }}{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load() }} ;;
    {% set unroll_tiles = (n + 127) // 128 <= 4 and not (k % 128 == 0 and k // 128 > 8) %}
    {% for t in range((n + 127) // 128 if unroll_tiles else 1) %}
tile_{{ t }}:
    SET LR2 LR8 ; {{ step('CR1', first=true) }} ; SET LR9 {{ cr.k }} ;;
    {% if m == 1 or k < 4 %}
    {{ step('CR1') }} ;;
    {% endif %}
    {% set unroll_chunks = k % 128 == 0 and (k // 128) <= 32 %}
    {% for c in range(k // 128 if unroll_chunks else 1) %}
chunk_{{ t }}_{{ c }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR7 LR9 ; SET LR3 CR0 ;;
    BLT.S LR7 LR1 chunk_end_{{ t }}_{{ c }} {% if not (m == 1 or k < 4) %}; DEC LR3 1{% endif %} ;;
    SET LR7 LR1 ;;
chunk_end_{{ t }}_{{ c }}:
    SUB LR9 LR9 LR7 ; DEC LR7 {% if m == 1 or k < 4 %}1{% else %}2{% endif %} ; INC LR2 1 ;;
lane_{{ t }}_{{ c }}:
    {% if m == 1 or k < 4 %}
    {{ step('LR3') }} ;;
    {{ step('LR3') }} ;;
    INC LR3 1 ; BLT.S LR3 LR7 lane_{{ t }}_{{ c }} ;;
    {% else %}
    {{ step('LR3') }} ; INC LR3 1 ; BLT.S LR3 LR7 lane_{{ t }}_{{ c }} ;;
    {% endif %}
    {% if not unroll_chunks %}BNE LR9 CR0 chunk_{{ t }}_{{ c }} ;;{% endif %}
    {% endfor %}
    {% if unroll_tiles %}
    {{ store(cr.tail if t == (n + 127) // 128 - 1 else cr.full) }}
    INC LR5 1 ;;
    {% else %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    INC LR5 1 ; B tile_{{ t }} ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR5 1 ;;
    {% endif %}
    {% endfor %}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
