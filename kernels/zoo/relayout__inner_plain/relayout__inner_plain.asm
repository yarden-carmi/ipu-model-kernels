{# Traverse channel planes, grouping up to nine consecutive width vectors.
   LR1/LR2 advance through source/destination rows in storage order. #}
{% set w = in0_d3 %}
{% set block = 4 * ((9 * w + 511) // 512) %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set a = cr.active ~ '.L' %}
{% set mul = 'MULT.RC.VE LR0 CR1 0 LR0 ' ~ a ~ ' ' ~ q %}
{% macro store(mask) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endmacro %}
{% macro count(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for i in range((n + 254) // 255) %}
    INC {{ reg }} {{ [255, n - 255 * i] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro pad(tag, n) %}
{% if n > 32 %}
    {{ count('LR9', n) }}
{{ tag }}_pad:
    {{ store(cr.zero) }} ; INC LR2 1 ; DEC LR9 1 ; BGT.S LR9 CR1 {{ tag }}_pad ;;
{% else %}
{% for i in range(n) %}
    {{ store(cr.zero) }} ; INC LR2 1 {% if loop.last and tag == 'full' %}; DEC LR3 1 ; BGT.S LR3 CR1 full_group{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% macro copy(next) %}
    {{ mul }} ; ACC.ADD.FIRST ; {{ store(cr.active) }} ; INC LR2 1 {% if next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% endmacro %}
{% macro group(tag, items, mask) %}
{% if w % 128 == 0 %}
{% set rows = items * (w // 128) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ copy(not loop.last) }}
{% endfor %}
{% else %}
    {{ count('LR9', rows - 1) }}
{{ tag }}_copy:
    {{ mul }} ; ACC.ADD.FIRST ; {{ store(cr.active) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; DEC LR9 1 ; BGT.S LR9 CR1 {{ tag }}_copy ;;
    {{ copy(false) }}
{% endif %}
{% else %}
    SET LR11 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ items }} ;;
{{ tag }}_item:
    SET LR15 {{ cr.pitch }} ;;
{{ tag }}_source:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR10 CR0 ; SET LR12 {{ cr.lanes }} ;;
    DEC LR15 1 ; BGT.S LR15 CR1 {{ tag }}_fragment ;;
    SET LR12 {{ cr.width_tail }} ;;
{{ tag }}_fragment:
    SET LR14 {{ cr.lanes }} ; SUB LR13 LR12 LR10 ;;
    SUB LR14 LR14 LR11 ;;
    BLE.S LR13 LR14 {{ tag }}_length ;;
    SET LR13 LR14 ;;
{{ tag }}_length:
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ; SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ; SET LR14 CR0 ;;
    INC LR14 8 ;;
    BLT.S LR13 LR14 {{ tag }}_short ;;
    ADDB LRD4 LR10 ; ADDB LRD6 LR11 ;;
{{ tag }}_eight:
    {{ mul }} ; ACC.RESHAPE LRD4 LRD6 0 ; INC LR10 8 ; INC LR11 8 ; DEC LR13 8 ;;
    BZ LR13 {{ tag }}_end_fragment ;;
    BLT.S LR13 LR14 {{ tag }}_reseed ;;
    ADDBI LRD4 8 ; ADDBI LRD6 8 ; B {{ tag }}_eight ;;
{{ tag }}_reseed:
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ; SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ;;
{{ tag }}_short:
    ADD LR10 LR10 LR13 ; ADD LR11 LR11 LR13 ; SET LR14 CR0 ;;
    INC LR14 8 ;;
    SUB LR14 LR14 LR13 ;;
    {# The active suffix of the lists ends at (next lane - 1). #}
    SET LR13 LR10 ;;
    DEC LR13 8 ;;
    ADDB LRD4 LR13 ; SET LR13 LR11 ;;
    DEC LR13 8 ;;
    {{ mul }} ; ACC.RESHAPE LRD4 LRD6 LR14 ; ADDB LRD6 LR13 ;;
{{ tag }}_end_fragment:
    BLT.S LR11 {{ cr.lanes }} {{ tag }}_not_full ;;
    {{ store(cr.active) }} ; INC LR2 1 ; SET LR11 CR0 ;;
{{ tag }}_not_full:
    BLT.S LR10 LR12 {{ tag }}_fragment ;;
    BNE LR15 CR0 {{ tag }}_source ;;
    DEC LR9 1 ; BGT.S LR9 CR1 {{ tag }}_item ;;
{% if (items * w) % 128 %}
    {{ store(mask) }} ; INC LR2 1 ;;
{% endif %}
{% endif %}
    {{ pad(tag, block - (items * w + 127) // 128) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
plane:
{% if in0_d2 >= 9 %}
    SET LR3 {{ cr.full_groups }} ;;
full_group:
    {{ group('full', 9, cr.full_mask) }}
{% if block == (9 * w + 127) // 128 %}
    DEC LR3 1 ; BGT.S LR3 CR1 full_group ;;
{% endif %}
{% endif %}
{% if in0_d2 % 9 %}
    {{ group('tail', in0_d2 % 9, cr.tail_mask) }}
{% endif %}
    DEC LR8 1 ; BGT.S LR8 CR1 plane ;;
    HALT ;;
