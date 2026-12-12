{# Both layouts are N,H,W,C-padded. Stream each spatial position's channel rows. #}
{% set chunks = (in0_d1 + 127) // 128 %}
{% set groups = in0_d0 * in0_d2 * in0_d3 %}
{% set last_ds = cr.tail_ds if in0_d1 % 128 else cr.full_ds %}
{% macro transfer(mask, prefetch=true, control='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if prefetch %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %}{{ control }} ;;
{% endmacro %}
{% macro group(tag, more) %}
{% if chunks - 1 <= 32 %}
{% for chunk in range(chunks - 1) %}
    {{ transfer(cr.full_ds) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
{{ tag }}_channels:
    {{ transfer(cr.full_ds, true, ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.chunk_limit ~ ' ' ~ tag ~ '_channels') }}
{% endif %}
    {{ transfer(last_ds, more, (' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.group_limit ~ ' spatial') if more else '') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR2 1 ; SET LR3 CR0 ;;
{% if groups > 1 %}
spatial:
    {{ group('main', true) }}
{% endif %}
    {{ group('last', false) }}
    HALT ;;
