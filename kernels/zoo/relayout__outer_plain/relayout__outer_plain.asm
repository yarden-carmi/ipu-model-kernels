{# Both ports have the same channel-lane layout. Stream physical rows in order. #}
{% set chunks = (in0_d1 - 1) // 128 %}
{% set groups = in0_d0 * in0_d2 %}
{% macro copy(mask, prefetch, control='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 16 off off LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if prefetch %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %}{{ control }} ;;
{% endmacro %}
{% macro full_rows(tag) %}
{% if chunks > 0 %}
    SET LR3 {{ cr.chunks }} ;;
{{ tag }}:
    {{ copy(cr.full, true, '; DEC LR3 1 ; BNE LR3 CR1 ' ~ tag) }}
{% endif %}
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if groups > 1 %}
    SET LR4 {{ cr.groups }} ;;
group:
    {{ full_rows('full') }}
    {{ copy(cr.active, true, '; DEC LR4 1 ; BNE LR4 CR1 group') }}
{% endif %}
    {{ full_rows('final_full') }}
    {{ copy(cr.active, false) }}
    HALT ;;
