{% set features = out0_d1 * out0_d3 %}
{% set full_tiles = (features - 1) // 16 %}
{% set last = (features - 1) % 16 + 1 %}

# Multiply in place from the source rows. In the scratch tile, lane
# 16*s+f holds the scaled product for sequence position s and feature f.
{% macro transpose(count, ds) %}
    SET LR10 {{ cr.scatter_lo }} ; SET LR11 {{ cr.scatter_hi }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for i in range(count) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADD LR5 LR5 {{ cr.blocks }} ;
{% if i + 1 < count %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; {% if i > 0 %}ADDBI LRD10 1 ;{% endif %} ;;
{% else %}
    {% if i > 0 %}ADDBI LRD10 1 ;{% endif %} INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tile }} LR6 ;;
{% endif %}
{% endfor %}
{% endmacro %}

# Gather contiguous runs of up to 16 features from the transposed tiles.
{% macro emit(count, ds) %}
    SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tile }} ;;
    SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; ADDB LRD8 LR7 ;;
{% for i in range((count + 15) // 16) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;
    {% if i > 0 %} ADDBI LRD8 -8 ; ADDBI LRD10 8 ;{% endif %}
{% if count - i * 16 > 8 %}
    ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADDBI LRD8 8 ; ADDBI LRD10 8 ;
{% endif %}
{% if (i + 1) * 16 >= count %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% else %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tile }} ;;
{% endif %}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR14 LR15 ;;
block:
    SET LR4 CR0 ;;
tile_loop:
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR8 {{ cr.indices_lo }} ;;
    SET LR9 {{ cr.indices_hi }} ; DEC LR6 1 ; SET LR7 CR0 ;;
    ADDB LRD8 LR4 ; SET LR12 CR0 ;;
    INC LR12 {{ [full_tiles - 1, 0] | max }} ;;
{% if full_tiles %}
transpose_loop:
{{ transpose(16, cr.active ~ '.L') }}
    BLT.S LR6 LR12 transpose_loop ;;
{% endif %}
{{ transpose(last, cr.active ~ '.H') }}
    SET LR12 CR0 ;;
    INC LR12 128 ;;
emit_loop:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% if features > 128 %}
{{ emit(128, cr.active ~ '.L') }}
{% endif %}
{{ emit((features - 1) % 128 + 1, cr.tail ~ '.L') }}
    INC LR4 1 ; DEC LR14 1 ; INC LR7 16 ;;
    BZ LR14 next_batch ;;
    BLT.S LR7 LR12 emit_loop ;;
    BLT.S LR4 LR12 tile_loop ;;
    INC LR3 1 ; BEQ CR0 CR0 block ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_stride }} ;;
    BLT.S LR2 LR13 batch ;;
    HALT ;;
