{% set features = out0_d3 %}
{% set tiles = (features + 15) // 16 %}
{% set chunks = (out0_d1 * features + 127) // 128 %}
{% macro transpose(count, ds, next, first) %}
    SET LR10 {{ cr.scatter_lo }} ; SET LR11 {{ cr.scatter_hi }} ; {% if first %} ADDB LRD8 LR4 ; {% endif %} ;;
{% for i in range(count) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADD LR5 LR5 {{ cr.blocks }} ;
{% if i + 1 < count %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; {% if i > 0 %} ADDBI LRD10 1 ; {% endif %} ;;
{% else %}
    {% if i > 0 %} ADDBI LRD10 1 ; {% endif %} INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tile }} LR6 ; {% if next %} LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
batch:
    SET LR14 LR15 ; SET LR3 LR2 ;;
    DEC LR14 8 ;;
block:
    SET LR4 CR0 ;;
tile_loop:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for h in range(out0_d1) %}
    SET LR5 LR3 ; SET LR8 {{ cr.indices_lo }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR9 {{ cr.indices_hi }} ;;
{% for i in range((features - 1) // 16) %}
    {{ transpose(16, cr.active ~ '.L', true, i == 0) }}
{% endfor %}
    {{ transpose((features - 1) % 16 + 1, cr.active ~ '.H', false, features <= 16) }}
    INC LR3 {{ features * ((in0_d1 + 127) // 128) }} ;;
{% endfor %}
{% for h in range(out0_d1) %}
    DEC LR3 {{ features * ((in0_d1 + 127) // 128) }} ;;
{% endfor %}
    SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR12 112 ;;
sample:
{% for c in range(chunks) %}
{% for i in range(out0_d1 * features) %}
{% set f = i % features %}
{% set d = i % 128 %}
{% if i // 128 == c and (f == 0 or f % 8 == 0 or d == 0) %}
{% set n = [8 - f % 8, features - f, 128 - d] | min %}
    SET LR6 CR0 ; SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ;;
    INC LR6 {{ (i // features) * tiles + f // 16 }} ; SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ;;
    ADDB LRD8 LR7 ; ADDBI LRD10 {{ d - (8 - n) }} ; LD.MULT R0 LR6 {{ cr.tile }} ;;
    ADDBI LRD8 {{ f % 16 - (8 - n) }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8 - n }} ; {% if d + n == 128 or i + n == out0_d1 * features %} INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active if d + n == 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; {% endif %} ;;
{% endif %}
{% endfor %}
{% endfor %}
    INC LR7 16 ; BLT.S LR7 LR12 sample ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    INC LR4 8 ; DEC LR14 8 ; BZ LR14 next_batch ;;
    BLT.S LR4 LR12 tile_loop ;;
    INC LR3 1 ; BEQ CR0 CR0 block ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_stride }} ;;
    BLT.S LR2 LR13 batch ;;
    HALT ;;
