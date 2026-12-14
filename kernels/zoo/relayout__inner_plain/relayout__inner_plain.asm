{# Identical lane and row layouts: stream each padded row. #}
{% macro copy(mask, next) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{mask}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 {{next}} ;;
{% endmacro %}
{% macro row(last) %}
{% if (in0_d2 - 1) // 128 <= 32 %}
{% for i in range((in0_d2 - 1) // 128) %}
    {{ copy(cr.full, '; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0') }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunk_{{ 'last' if last else 'loop' }}:
    {{ copy(cr.full, '; INC LR4 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0 ; BLT.S LR4 ' ~ cr.chunks ~ ' chunk_' ~ ('last' if last else 'loop')) }}
{% endif %}
{% if last %}
    {{ copy(cr.tail, '') }}
{% else %}
    {{ copy(cr.tail, '; INC LR3 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0 ; BLT.S LR3 ' ~ cr.rows ~ ' row') }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% if in0_d0 * in0_d1 > 1 %}
row:
    {{ row(false) }}
{% endif %}
    {{ row(true) }}
    HALT ;;
