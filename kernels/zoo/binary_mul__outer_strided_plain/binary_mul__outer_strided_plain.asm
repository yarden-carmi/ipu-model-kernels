{% set features = out0_d1 * out0_d3 %}
{% set full_tiles = (features - 1) // 16 %}
{% set last = (features - 1) % 16 + 1 %}

# Form a scratch tile of eight positions by sixteen scaled features.
{% macro transpose(count, ds) %}
    SET LR10 {{ cr.scatter_lo }} ; SET LR11 {{ cr.scatter_hi }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for i in range(count) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADD LR5 LR5 {{ cr.blocks }} ;
{% if i > 0 %} ADDBI LRD10 1 ; {% endif %}
{% if i + 1 < count %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% else %}
    INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tile }} LR6 ;;
{% endif %}
{% endfor %}
{% endmacro %}

# The two gather index vectors are invariant across tiles. Refill R0
# on the last gather from each tile, while advancing the destination.
{% macro emit(count, ds, more) %}
    SET LR0 {{ cr.indices_lo }} ; SET LR1 {{ cr.indices_hi }} ;;
{% for i in range((count + 7) // 8) %}
    MULT.VE LR5 CR1 0 LR5 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE {% if i % 2 %} LRD10 {% else %} LRD8 {% endif %} LRD0 0 ;
{% if i > 0 %} ADDBI LRD0 8 ; {% endif %}
{% if i % 2 or i + 1 == (count + 7) // 8 %}
{% if i + 1 < (count + 7) // 8 or more %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tile }} ;
{% endif %}
{% endif %}
{% if i + 1 == (count + 7) // 8 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ;;
{% else %}
    ;;
{% endif %}
{% endfor %}
{% endmacro %}

    SET LR12 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR14 LR15 ;;
block:
    SET LR4 CR0 ;;
tile_loop:
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR8 {{ cr.indices_lo }} ;;
    SET LR9 {{ cr.indices_hi }} ; DEC LR6 1 ; SET LR7 CR0 ;;
    ADDB LRD8 LR4 ; INC LR7 {{ [full_tiles - 1, 0] | max }} ; SET LR0 CR0 ;;
{% if full_tiles %}
transpose_loop:
{{ transpose(16, cr.active ~ '.L') }}
    BLT.S LR6 LR7 transpose_loop ;;
{% endif %}
{{ transpose(last, cr.active ~ '.H') }}
    # Initialize the two halves of a scratch row's gather once per tile.
    # Each emitted position advances both halves by one 16-lane group.
    SET LR7 CR0 ; SET LR5 CR0 ; SET LR8 {{ cr.indices_lo }} ;;
    SET LR9 {{ cr.indices_hi }} ; SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ;;
    ADDBI LRD10 8 ;;
emit_loop:
    SET LR6 CR0 ; INC LR7 16 ; LD.MULT R0 LR6 {{ cr.tile }} ;;
{% if features > 128 %}
{{ emit(128, cr.active ~ '.L', true) }}
{% endif %}
{{ emit((features - 1) % 128 + 1, cr.tail ~ '.L', false) }}
    INC LR4 1 ; DEC LR14 1 ; ADDBI LRD8 16 ;;
    ADDBI LRD10 16 ; BZ LR14 next_batch ;;
    INC LR6 {{ 129 - (features + 15) // 16 }} ;;
    BLT.S LR7 LR6 emit_loop ;;
    BLT.S LR4 LR6 tile_loop ;;
    INC LR3 1 ; BEQ CR0 CR0 block ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_stride }} ;;
    BLT.S LR2 LR13 batch ;;
    HALT ;;
