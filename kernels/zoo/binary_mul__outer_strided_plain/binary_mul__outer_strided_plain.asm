{% set features = out0_d3 %}
{% set full_tiles = (features - 1) // 16 %}
{% set last = (features - 1) % 16 + 1 %}

# Multiply in place from the source rows. In the scratch tile, lane
# 16*s+f holds the scaled product for sequence position s and feature f.
{% macro transpose(count, ds, next, first) %}
    SET LR10 {{ cr.scatter_lo }} ; SET LR11 {{ cr.scatter_hi }} ; {% if first %} ADDB LRD8 LR4 ; {% endif %} ;;
{% for i in range(count) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADD LR5 LR5 {{ cr.blocks }} ;
{% if i + 1 < count %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; {% if i > 0 %}ADDBI LRD10 1 ;{% endif %} ;;
{% else %}
    {% if i > 0 %}ADDBI LRD10 1 ;{% endif %} INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tile }} LR6 ; {% if next %} LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}

{% set second_tiles = full_tiles + (1 if last > 8 else 0) %}
{% macro gather(i, advance, dest, finish, first, sample_index, bump) %}
    {{ 'MULT.VE' if i < 2 else 'MULT.RC.VE' }} {{ 'LR0' if i % 2 == 0 else 'LR12' }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;
{% if first %}
    {% if sample_index %}
    ADDBI LRD10 {{ -(8 + 16 * (second_tiles - 1)) }} ; ADDBI LRD8 8 ;
    {% else %}
    SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ;
    {% endif %}
{% else %}
    ADDBI LRD10 {{ dest }} ; {% if advance %} ADDBI LRD8 8 ; {% endif %}
{% endif %}
{% if bump %} INC LR1 1 ; {% endif %}
{% if finish %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;
{% endif %}
    ;;
{% endmacro %}

{% macro sample(sample_index) %}
{% for i in range(full_tiles + 1) %}
{{ gather(i, false, 16, false, i == 0, sample_index, i == 1) }}
{% endfor %}
{% for i in range(second_tiles) %}
{{ gather(i, i == 0, 8 - 16 * full_tiles if i == 0 else 16, i + 1 == second_tiles, false, sample_index, full_tiles == 0) }}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
batch:
    SET LR7 CR0 ;;
head:
    SET LR14 LR15 ; SET LR3 LR2 ;;
    DEC LR14 8 ;;
block:
    SET LR4 CR0 ;;
tile_loop:
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR8 {{ cr.indices_lo }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR9 {{ cr.indices_hi }} ; DEC LR6 1 ;;
{% for i in range(full_tiles) %}
{{ transpose(16, cr.active ~ '.L', true, i == 0) }}
{% endfor %}
{{ transpose(last, cr.active ~ '.H', false, full_tiles == 0) }}
    # Keep all transposed rows resident while emitting the eight samples.
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(full_tiles + 1) %}
    {% if i < 2 %} LD.MULT R{{ i }} LR6 {{ cr.tile }} ; {% else %} LD.MULT.CYCLIC LR6 {{ cr.tile }} {{ 'LR0' if i == 2 else 'LR12' }} ; {% endif %}
    INC LR6 1 ; {% if i == 0 %} SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ; {% endif %} ;;
{% endfor %}
{% for s in range(8) %}
{{ sample(s) }}
{% endfor %}
    INC LR4 8 ; DEC LR14 8 ; BZ LR14 next_head ;;
    BLT.S LR4 LR12 tile_loop ;;
    INC LR3 1 ; BEQ CR0 CR0 block ;;
next_head:
    INC LR2 {{ out0_d3 * ((in0_d1 + 127) // 128) }} ; INC LR7 1 ; SET LR5 CR0 ;;
    INC LR5 {{ out0_d1 }} ;;
    BLT.S LR7 LR5 head ;;
    ADD LR2 LR2 {{ cr.batch_gap }} ;;
    BLT.S LR2 LR13 batch ;;
    HALT ;;
