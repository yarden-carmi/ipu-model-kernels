{# Outer products: each scalar from the K-lane activation row multiplies
   one weight row holding a tile of output channels. #}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro prefetch() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro chunk(label, count) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ; SET LR7 CR0 ;;
    {{ prefetch() }} ; INC LR2 1{% if count > 1 %} ; DEC LR3 1{% endif %} ;;
{% if count > 1 %}
    {% if count == 2 %}DEC LR7 1{% else %}INC LR7 {{ count - 3 }}{% endif %} ;;
{{ label }}_lane:
    {{ mac() }} ; {{ prefetch() }} ; INC LR3 1 ; BLT.S LR3 LR7 {{ label }}_lane ;;
{% endif %}
    {{ mac() }}{% if count > 1 %} ; INC LR3 1{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.out0_d1 }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ;;
{% set full_chunks = (s0_k - 1) // 128 %}
{% if full_chunks <= 32 %}
{% for i in range(full_chunks) %}
    {{ chunk('full_' ~ i, 128) }}
{% endfor %}
{% else %}
full_chunk:
    {{ chunk('full', 128) }}
    DEC LR9 1 ; BLT.S CR1 LR9 full_chunk ;;
{% endif %}
    {{ chunk('tail', (s0_k - 1) % 128 + 1) }}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.addend }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_addend }}.L ; ACC.ADD ; DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }}
    INC LR5 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR5 1 ; SET LR8 LR2 ; DEC LR10 1 ; BLT.S CR1 LR10 row ;;
    HALT ;;
