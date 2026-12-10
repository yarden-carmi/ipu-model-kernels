{# Gather a token chunk one feature at a time. Within a feature block,
   all gathers start from the same input row, so the store word can
   prefetch that row for the next feature. #}
{% macro chunk(tokens, mask, name) %}
    SET LR9 LR11 ; ADD LR8 LR12 LR10 ; SET LR15 CR0 ;;
    SUB LR8 LR8 {{ cr.token_chunks }} ; INC LR15 127 ;;
{{ name }}_block:
    SET LR5 CR0 ; BLT.S LR15 {{ cr.features }} {{ name }}_preload ;;
    SET LR15 {{ cr.features }} ;;
    DEC LR15 1 ;;
{{ name }}_preload:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR2 LR9 ;;
{{ name }}_feature:
{% if tokens == 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SET LR7 CR0 ; ADD LR8 LR8 {{ cr.token_chunks }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% else %}
{% for block in range((tokens + 31) // 32) %}
{% for lane in range([32, tokens - 32 * block] | min) %}
{% set pos = block * 32 + lane %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7
    {%- if pos %} ; ADDBI LRD6 1{% else %} ; SET LR7 CR0 ; ADD LR8 LR8 {{ cr.token_chunks }}{% endif %}
    {%- if pos + 1 < tokens %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.feature_rows }}
    {%- else %} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR2 LR9 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8
    {%- endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
    INC LR1 1 ; ADDBI LRD4 1 ; BLT.S LR1 LR15 {{ name }}_feature ;;
    INC LR9 1 ; INC LR15 128 ; BLT.S LR1 {{ cr.features }} {{ name }}_block ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR11 LR13 ;;
{% if in0_d1 // 128 %}
full_chunk:
    SET LR1 CR0 ;;
    {{ chunk(128, cr.active, 'full') }}
    INC LR10 1 ; ADD LR11 LR11 {{ cr.chunk_step }} ; BLT.S LR10 {{ cr.full_chunks }} full_chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    SET LR1 CR0 ;;
    {{ chunk(in0_d1 % 128, cr.tail, 'tail') }}
{% endif %}
    ADD LR12 LR12 {{ cr.output_batch }} ; ADD LR13 LR13 {{ cr.input_batch }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batches }} batch ;;
    HALT ;;
