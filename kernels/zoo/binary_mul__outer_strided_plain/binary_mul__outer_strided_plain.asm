{% set tiles = (out0_d3 + 15) // 16 %}
{% set full_tiles = (out0_d3 - 1) // 16 %}
{% set last = (out0_d3 - 1) % 16 + 1 %}
{% macro transpose(count, ds, first) %}
    SET LR10 {{ cr.scatter_lo }} ; SET LR11 {{ cr.scatter_hi }} ; {% if first %} ADDB LRD8 LR4 ; {% endif %} ;;
{% for i in range(count) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; ADD LR5 LR5 {{ cr.blocks }} ;
    {% if i + 1 < count %} LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %}
    {% if i > 0 %} ADDBI LRD10 1 ; {% endif %}
    {% if i + 1 == count %} INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.tile }} LR6 ; {% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
    INC LR12 128 ; SUB LR13 LR13 {{ cr.batch_gap }} ;;
batch:
    SET LR3 LR2 ; SET LR14 LR15 ;;
    DEC LR14 8 ;;
block:
    SET LR4 CR0 ;;
tile_loop:
    DEC LR12 16 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for h in range(out0_d1) %}
    SET LR5 LR3 ; SET LR8 {{ cr.indices_lo }} ;;
{% set offset = h * out0_d3 * ((in0_d1 + 127) // 128) %}
{% for chunk in range((offset + 126) // 127) %}
    INC LR5 {{ [127, offset - chunk * 127] | min }} ;;
{% endfor %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR9 {{ cr.indices_hi }} ;;
{% for t in range(full_tiles) %}
{{ transpose(16, cr.active ~ '.L', t == 0) }}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endfor %}
{{ transpose(last, cr.active ~ '.H', full_tiles == 0) }}
{% endfor %}
    SET LR7 CR0 ;;
sample:
    INC LR1 1 ;;
{% for h in range(out0_d1) %}
{% for f in range(0, out0_d3, 8) %}
{% set count = [8, out0_d3 - f] | min %}
    SET LR6 CR0 ; SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ;;
    INC LR6 {{ h * tiles + f // 16 }} ; SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; LD.MULT R0 LR6 {{ cr.tile }} ;;
    ADDBI LRD8 {{ f % 16 - (8-count) }} ; ADDBI LRD10 {{ f - (8-count) }} ;;
    ADDB LRD8 LR7 ;;
{% if f + count == out0_d3 %}
    SET LR6 LR1 ;;
{% for chunk in range((h * out0_d2 + 126) // 127) %}
    INC LR6 {{ [127, h * out0_d2 - chunk * 127] | min }} ;;
{% endfor %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-count }} ;
    {% if f + count == out0_d3 %} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR7 16 ; BLT.S LR7 LR12 sample ;;
    INC LR12 16 ;;
    INC LR4 8 ; DEC LR14 8 ; BZ LR14 next_batch ;;
    BLT.S LR4 LR12 tile_loop ;;
    INC LR3 1 ; BEQ CR0 CR0 block ;;
next_batch:
{% for chunk in range(((out0_d1 - 1) * out0_d2 + 126) // 127) %}
    INC LR1 {{ [127, (out0_d1 - 1) * out0_d2 - chunk * 127] | min }} ;;
{% endfor %}
    ADD LR2 LR2 {{ cr.batch_gap }} ; BLT.S LR2 LR13 batch ;;
    HALT ;;
