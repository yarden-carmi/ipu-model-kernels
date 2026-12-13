{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% macro product() -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }}
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% macro lut(table) %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}

{% macro row(tag, valid, ds) %}
    SET LR15 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ valid }} ;;
{{ tag }}_segment:
    SET LR4 LR10 ; BLT.S LR10 LR11 {{ tag }}_count ;;
    SET LR4 LR11 ;;
{{ tag }}_count:
    SUB LR10 LR10 LR4 ; SUB LR11 LR11 LR4 ;;
    DEC LR4 1 ; BEQ LR4 CR1 {{ tag }}_single ;;
    {{ product() }} ; ACC.RESHAPE LRD4 LRD14 7 ; ADD LR2 LR2 {{ cr.chunks }} ; DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ LR4 CR1 {{ tag }}_last ;;
{{ tag }}_pixel:
    {{ product() }} ; ACC.RESHAPE LRD4 LRD14 7 ; ADDBI LRD14 1 ; ADD LR2 LR2 {{ cr.chunks }} ; DEC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S CR1 LR4 {{ tag }}_pixel ;;
{{ tag }}_last:
    {{ product() }} ; ACC.RESHAPE LRD4 LRD14 7 ; ADDBI LRD14 1 ; B {{ tag }}_advance ;;
{{ tag }}_single:
    {{ product() }} ; ACC.RESHAPE LRD4 LRD14 7 ;;
{{ tag }}_advance:
    ADDBI LRD14 1 ; BEQ LR11 CR0 {{ tag }}_token ;;
    ADD LR2 LR2 {{ cr.chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B {{ tag }}_store ;;
{{ tag }}_token:
    SET LR2 LR13 ; SET LR11 CR0 ; ADDBI LRD4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR11 {{ out0_d3 }} ; BNE LR10 CR0 {{ tag }}_segment ;;
{{ tag }}_store:
    {{ store(ds) }} ; INC LR3 1 ;;
{% endmacro %}
{% macro group(tag, items, ds) %}
    {% set length = items * out0_d3 %}
    {% if length // 128 %}
    SET LR6 CR0 ;;
    INC LR6 {{ length // 128 }} ;;
{{ tag }}_rows:
    {{ row(tag ~ '_full', 128, full) }}
    DEC LR6 1 ; BNE LR6 CR1 {{ tag }}_rows ;;
    {% endif %}
    {% if length % 128 %}
    {{ row(tag ~ '_tail', length % 128, ds) }}
    {% endif %}
    {% set padding_rows = (16*out0_d3+127)//128 - (length+127)//128 %}
    {% if padding_rows %}
    SET LR6 CR0 ;;
    INC LR6 {{ padding_rows }} ;;
{{ tag }}_pad:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; {{ store(full) }} ; INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 {{ tag }}_pad ;;
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    {# Retain the seed's width-dependent coefficient synthesis. #}
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR6 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; BLT.S LR6 LR7 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; DEC LR3 1 ;;
batch:
    SET LR9 LR1 ; SET LR8 {{ cr.out0_d1 }} ;;
head:
    SET LR13 LR9 ; SET LR7 {{ cr.chunks }} ;;
{% if out0_d2 > 128 %}
chunk:
    BEQ LR7 CR1 last_chunk ;;
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR2 LR13 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR11 {{ out0_d3 }} ;;
    SET LR12 CR0 ;;
    INC LR12 8 ;;
chunk_group:
    {{ group('regular', 16, cr.ds_pair ~ '.L') }}
    DEC LR12 1 ; BNE LR12 CR1 chunk_group ;;
    INC LR13 1 ; DEC LR7 1 ; B chunk ;;
{% endif %}
last_chunk:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR2 LR13 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR11 {{ out0_d3 }} ;;
    {% set items = (out0_d2 - 1) % 128 + 1 %}
    {% if items // 16 %}
    SET LR12 CR0 ;;
    INC LR12 {{ items // 16 }} ;;
last_group:
    {{ group('last_full', 16, cr.ds_pair ~ '.L') }}
    DEC LR12 1 ; BNE LR12 CR1 last_group ;;
    {% endif %}
    {% if items % 16 %}
    {{ group('last_tail', items % 16, cr.ds_pair ~ '.H') }}
    {% endif %}
    ADD LR9 LR9 {{ cr.head_step }} ; DEC LR8 1 ; BNE LR8 CR1 head ;;
    ADD LR1 LR1 {{ cr.batch_rows }} ;;
    BLT.S LR1 {{ cr.batch_end }} batch ;;
    HALT ;;
