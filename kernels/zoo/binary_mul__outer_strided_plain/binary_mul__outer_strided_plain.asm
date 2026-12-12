{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% macro product(slot='LR0') -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }}
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% macro lut(table) %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    {# Seed's 1/sqrt(head width) coefficient, broadcast in R0. #}
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR4 1 ; BLT.S LR4 LR7 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; DEC LR3 1 ;;

{# One feature row supplies the selected token lane. Scatter the real
   product straight into its output column; load the next feature ahead. #}
{% set cached = out0_d3 <= 128 %}
{% set first_slot = 'LR7' if cached else 'LR0' %}
{% macro gather(tag, n, ds) %}
    SET LR4 {{ 'LR2' if cached else 'LR10' }} ; SET LR13 CR0 ; SET LR15 CR0 ;;
    {% if not cached %}LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;{% endif %} ADDB LRD12 LR9 ; INC LR3 1 ;;
    {% if n > 1 %}
    {{ product(first_slot) }} ; ACC.RESHAPE LRD12 LRD14 7 ; ADD LR4 LR4 {{ cr.feature_stride }} ; SET LR11 CR0
    ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {% if n > 2 %}
    INC LR11 {{ n - 2 }} ;;
{{ tag }}_column:
    {{ product() }} ; ACC.RESHAPE LRD12 LRD14 7 ; ADDBI LRD14 1 ; ADD LR4 LR4 {{ cr.feature_stride }}
    ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; DEC LR11 1 ; BLT.S CR1 LR11 {{ tag }}_column ;;
    {% endif %}
    {% endif %}
    {{ product('LR0' if n > 1 else first_slot) }} ; ACC.RESHAPE LRD12 LRD14 7 {% if n > 1 %}; ADDBI LRD14 1{% endif %}
    ; {{ store(ds) }} ;;
{% endmacro %}

{% if cached %}
    SET LR7 CR0 ;;
    INC LR7 128 ;;
{% endif %}
head:
    SET LR2 LR1 ; SET LR5 LR6 ;;
batch:
    SET LR8 CR0 ; SET LR9 CR0 ;;
{% if cached %}
token_chunk:
    {# Keep the first feature row resident while traversing its token lanes. #}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR7 ;;
{% endif %}
token:
    {# LR2 holds the first feature at the token chunk; LR9 is its lane. #}
    {% if not cached %}SET LR10 LR2 ;;{% endif %}
{% set chunks = (out0_d3 - 1) // 128 %}
{% if chunks %}
    SET LR7 CR0 ;;
    {% for i in range((chunks + 127) // 128) %}
    INC LR7 {{ min(128, chunks - i * 128) }} ;;
    {% endfor %}
wide:
    {{ gather('wide', 128, cr.ds_full) }}
    ADD LR10 LR4 {{ cr.feature_stride }} ; DEC LR7 1 ; BLT.S CR1 LR7 wide ;;
{% endif %}
    {{ gather('tail', (out0_d3 - 1) % 128 + 1, cr.ds_tail) }}
    INC LR8 1 ; INC.MODP2 LR9 CR1 7 ;;
    BNE LR9 CR0 next_token ;;
    INC LR2 1 {% if cached %}; BLT.S LR8 {{ cr.tokens }} token_chunk {% endif %} ;;
    {% if cached %}B batch_end ;;{% endif %}
next_token:
    BLT.S LR8 {{ cr.tokens }} token ;;
{% if cached %}
batch_end:
{% endif %}
    {# Undo the token-chunk advance while stepping to the next batch. #}
    ADD LR2 LR2 {{ cr.batch_step }} ; DEC LR5 1 ; BLT.S CR1 LR5 batch ;;
    ADD LR1 LR1 {{ cr.head_step }} ;;
    BLT.S LR1 {{ cr.head_end }} head ;;
    HALT ;;
