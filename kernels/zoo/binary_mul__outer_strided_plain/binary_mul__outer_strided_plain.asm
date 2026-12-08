{% set features = out0_d3 %}
{% set full_tiles = (features - 1) // 16 %}
{% set last = (features - 1) % 16 + 1 %}

# Multiply in place from the source rows. In the scratch tile, lane
# 16*s+f holds the scaled product for sequence position s and feature f.
{% macro transpose(count, ds, next) %}
    SET LR10 {{ cr.scatter_lo }} ; SET LR11 {{ cr.scatter_hi }} ;;
{% for i in range(count) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADD LR5 LR5 {{ cr.blocks }} ;
{% if i + 1 < count %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; {% if i > 0 %}ADDBI LRD10 1 ;{% endif %} ;;
{% else %}
    {% if i > 0 %}ADDBI LRD10 1 ;{% endif %} INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tile }} LR6 ; {% if next %} LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}

{% macro gather(i, advance, dest, finish, first) %}
    {{ 'MULT.VE' if i < 2 else 'MULT.RC.VE' }} {{ 'LR0' if i % 2 == 0 else 'LR12' }} CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;
{% if first %}
    SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; DEC LR14 1 ;
{% else %}
    ADDBI LRD10 {{ dest }} ; {% if advance %} ADDBI LRD8 8 ; {% endif %}
{% endif %}
{% if finish %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;
{% endif %}
    ;;
{% endmacro %}

{% macro sample() %}
{% for i in range(full_tiles + 1) %}
{{ gather(i, false, 16, false, i == 0) }}
{% endfor %}
{% set second_tiles = full_tiles + (1 if last > 8 else 0) %}
{% for i in range(second_tiles) %}
{{ gather(i, i == 0, 8 - 16 * full_tiles if i == 0 else 16, i + 1 == second_tiles, false) }}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
{% for h in range(out0_d1) %}
    SET LR3 LR2 ; SET LR14 LR15 ;;
{% if h %}
    INC LR3 {{ h * out0_d3 * ((in0_d1 + 127) // 128) }} ;;
{% endif %}
block_{{ h }}:
    SET LR4 CR0 ;;
tile_loop_{{ h }}:
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR8 {{ cr.indices_lo }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR9 {{ cr.indices_hi }} ; DEC LR6 1 ;;
    ADDB LRD8 LR4 ;;
{% for i in range(full_tiles) %}
{{ transpose(16, cr.active ~ '.L', true) }}
{% endfor %}
{{ transpose(last, cr.active ~ '.H', false) }}
    # Keep all transposed rows resident while emitting the eight samples.
    SET LR6 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; INC LR5 7 ; DEC LR6 1 ;;
{% for i in range(full_tiles + 1) %}
    {% if i < 2 %} LD.MULT R{{ i }} LR6 {{ cr.tile }} ; {% else %} LD.MULT.CYCLIC LR6 {{ cr.tile }} {{ 'LR0' if i == 2 else 'LR12' }} ; {% endif %}
    INC LR6 1 ; {% if i == 0 %} SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ; {% endif %} ;;
{% endfor %}
emit_loop_{{ h }}:
{{ sample() }}
{% if out0_d2 % 8 %}
    INC LR1 1 ; BZ LR14 next_head_{{ h }} ;;
{% endif %}
    {% if out0_d2 % 8 == 0 %} INC LR1 1 ; {% endif %} ADDBI LRD8 8 ; DEC LR5 1 ; BLT.S CR0 LR5 emit_loop_{{ h }} ;;
    INC LR4 8 ; BZ LR14 next_head_{{ h }} ;;
    BLT.S LR4 LR12 tile_loop_{{ h }} ;;
    INC LR3 1 ; BEQ CR0 CR0 block_{{ h }} ;;
next_head_{{ h }}:
{% endfor %}
    ADD LR2 LR2 {{ cr.batch_stride }} ;;
    BLT.S LR2 LR13 batch ;;
    HALT ;;
