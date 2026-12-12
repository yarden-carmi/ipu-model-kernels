{% set span = in0_d2 * in0_d3 %}
{% set step = 8 if span % 8 == 0 and out0_d2 % 8 == 0 else 1 %}
{% set full = cr.full ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qy = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set wide = cr.inf_mask ~ '.H' %}
{% set wc = (out0_d2 + 127) // 128 %}
{% set hc = (out0_d1 + 127) // 128 %}
{% set ht = (out0_d1 - 1) % 128 + 1 %}

{% macro num(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if n >= 2 ** (shift + 7) %}
{% for bit in range(7) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if (n // (2 ** shift)) % 128 %}
    INC {{ reg }} {{ (n // (2 ** shift)) % 128 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}

{% macro indices(lo, hi) %}
    SET {{ lo }} CR0 ; SET {{ hi }} CR0 ;;
{% if step == 8 %}
    INC {{ lo }} 3 ; INC {{ hi }} 7 ;;
{% for a, b in [(2,6),(1,5),(0,4)] %}
{% for bit in range(8) %}
    ADD {{ lo }} {{ lo }} {{ lo }} ; ADD {{ hi }} {{ hi }} {{ hi }} ;;
{% endfor %}
    INC {{ lo }} {{ a }} ; INC {{ hi }} {{ b }} ;;
{% endfor %}
{% endif %}
{% endmacro %}

# LR2/LR3 walk physical rows/lanes; LR4 counts logical values until padding.
{% macro gather(tag, gain, width) %}
    {{ indices('LR6', 'LR7') }}
    {{ indices('LR8', 'LR9') }}
    {{ num('LR5', width) }}
    ADDB LRD6 LR3 ;;
{{ tag }}_load:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{{ tag }}_lanes:
    MULT.VE LR0 {{ gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.RESHAPE LRD6 LRD8 {{ 8-step }} ; INC LR3 {{ step }} ; DEC LR4 {{ step }} ; DEC LR5 {{ step }} ;;
    BEQ LR4 CR0 {{ tag }}_group ; ADDBI LRD6 {{ step }} ; ADDBI LRD8 {{ step }} ;;
    BNE LR3 {{ cr.full }}.H {{ tag }}_check ;;
    ADDBI LRD6 -128 ; SET LR3 CR0 ; INC LR2 1 ; BNE LR5 CR0 {{ tag }}_load ;;
    BEQ CR0 CR0 {{ tag }}_done ;;
{{ tag }}_group:
    ADDBI LRD6 {{ -(span % 128 or 128) }} ; SET LR3 CR0 ; INC LR2 1 ;;
    {{ num('LR4', span) }}
    BNE LR5 CR0 {{ tag }}_load ;;
    BEQ CR0 CR0 {{ tag }}_done ;;
{{ tag }}_check:
    BNE LR5 CR0 {{ tag }}_lanes ;;
{{ tag }}_done:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% endmacro %}

{% macro sharpen(ds, offset) %}
    LD.MULT R0 {{ offset }} {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ qx }} {{ cr.gate }} {{ offset }} ;;
{% endmacro %}

{% macro compare(tag, ds) %}
    {% set width = 128 if tag == 'full' else (out0_d2 - 1) % 128 + 1 %}
    SET LR10 LR2 ; SET LR11 LR3 ; SET LR12 LR4 ;;
    {{ gather(tag ~ '_positive', cr.gain, width) }}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qy }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ wide }} {{ cr.gate }} LR0 ;;
    {{ sharpen(ds, 'LR0') }}
    SET LR2 LR10 ; SET LR3 LR11 ; SET LR4 LR12 ;;
    {{ gather(tag ~ '_negative', cr.neg_gain, width) }}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qy }} ; ACC.ADD ;;
    SET LR5 CR1 ; ACTIVATE.QUANTIZE relu6 {{ ds }}.L {{ wide }} {{ cr.gate }} LR5 ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    {{ sharpen(ds, 'LR5') }}
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    SUB LR5 LR14 LR1 ;;
    MULT.EE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ; INC LR5 2 ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ qo }} {{ cr.gate }} LR5 ;;
    INC LR1 1 ;;
{% endmacro %}

# Materialize a six in the first lane from the +inf mask and relu6.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR5 CR1 ;;
    INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR5 {{ cr.inf_mask }}.L {{ qx }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR5 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
    {{ num('LR4', span) }}
tile:
    # LR13 counts tiles down. Derive the batch and height chunk once per tile.
    {{ num('LR11', out0_d0 * hc) }}
    SUB LR11 LR11 LR13 ;;
    {{ num('LR5', hc) }}
batch_index:
    BLT.S LR11 LR5 tile_index ;;
    SUB LR11 LR11 LR5 ; BEQ CR0 CR0 batch_index ;;
tile_index:
    DEC LR5 1 ;;
    {{ num('LR12', 128 * wc) }}
    BNE LR11 LR5 tile_extent ;;
    {{ num('LR12', ht * wc) }}
tile_extent:
    # Compare's register set is full; reconstruct output index after filling the tile.
    ADD LR14 LR14 LR12 ;;
row:
    {{ num('LR15', wc - 1) }}
    BEQ LR15 CR0 tail ;;
chunk:
    {{ compare('full', cr.full) }}
    DEC LR15 1 ;;
    BNE LR15 CR0 chunk ;;
tail:
    {{ compare('tail', cr.tail) }}
    BNE LR1 LR14 row ;;
    {{ num('LR11', out0_d0 * hc) }}
    SUB LR11 LR11 LR13 ; SET LR10 CR0 ;;
    {{ num('LR5', hc) }}
    {{ num('LR12', out0_d2 * hc) }}
out_batch:
    BLT.S LR11 LR5 out_chunk ;;
    SUB LR11 LR11 LR5 ; ADD LR10 LR10 LR12 ; BEQ CR0 CR0 out_batch ;;
out_chunk:
    ADD LR10 LR10 LR11 ; DEC LR5 1 ;;
    {{ num('LR12', 128 * wc + 2) }}
    BNE LR11 LR5 out_columns ;;
    {{ num('LR12', ht * wc + 2) }}
out_columns:
    {{ num('LR11', out0_d2) }}
    SET LR15 CR0 ;;
column:
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR5 LR12 ;;
    ADDB LRD6 LR15 ;;
    {{ num('LR6', wc) }}
    LD.MULT R0 LR5 {{ cr.gate }} ;;
gather_column:
    SUB LR5 LR5 LR6 ;;
    SET LR8 CR0 ;;
    INC LR8 3 ;;
    BLT.S LR5 LR8 column_last ;;
    MULT.VE LR0 {{ cr.neg_gain }} 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD6 LRD8 7 ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    ADDBI LRD8 1 ; BEQ CR0 CR0 gather_column ;;
column_last:
    MULT.VE LR0 {{ cr.neg_gain }} 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD6 LRD8 7 ; SET LR5 CR1 ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    MULT.EE LR0 {{ cr.bias }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ qo }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.EE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ full }} {{ qo }} ; ACC.SUB ;;
    # Compare scratch starts at row 3; its rows are ordered in reverse.
{% if ht != 128 %}
    {{ num('LR6', 127 * wc + 3) }}
    BLT.S LR12 LR6 store_short ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR10 ; BEQ CR0 CR0 column_next ;;
{% if ht != 128 %}
store_short:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ qo }} {{ cr.out0 }} LR10 ;;
{% endif %}
column_next:
    {{ num('LR6', hc) }}
    ADD LR10 LR10 LR6 ; INC.MODP2 LR15 CR1 7 ; DEC LR11 1 ;;
    BEQ LR11 CR0 tile_next ;;
    BNE LR15 CR0 column ;;
    DEC LR12 1 ; BEQ CR0 CR0 column ;;
tile_next:
    DEC LR13 1 ;;
    BNE LR13 CR0 tile ;;
    HALT ;;
