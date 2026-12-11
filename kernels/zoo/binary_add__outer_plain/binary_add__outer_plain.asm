{% macro add_input(following='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR1 1 {% if following %}; LD.MULT R1 LR2 {{ cr.operand }}{% endif %} ;;
{% endmacro %}
{% macro store(mask, following='') %}
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ following }} ;;
{% endmacro %}
{% set compact = inner < in0_d2 * in0_d3 and inner <= in0_d0 * in0_d3 %}
{% set full = (in0_d2 - 1) // 128 %}
{% macro next_chunk(load_operand) %}
    {{ add_input(load_operand) }}
    {{ store('CR15', '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ('' if compact else ' ; INC LR2 1')) }}
{% endmacro %}
{% macro column_body(tag, following='') %}
{% if full > 0 %}
    {{ next_chunk(true) }}
{% endif %}
{% if full <= 33 %}
{% for chunk in range(1, full) %}
    {{ next_chunk(not compact) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
{{ tag }}_chunk:
    {{ next_chunk(not compact) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.penultimate_chunk }} {{ tag }}_chunk ;;
{% endif %}
    {{ add_input(full == 0 or not compact) }}
    {{ store(cr.last_tail, following) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ; SET LR7 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR8 CR0 ;;
plane:
    SET LR2 LR9 ; SET LR10 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d3 > 1 %}
column:
    {{ column_body('loop', '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 ' ~ cr.penultimate_column ~ ' column') }}
{% endif %}
    {{ column_body('last') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.last_plane }} plane ;;
    ADD LR9 LR9 {{ cr.operand_plane }} ; INC LR7 1 ; BLT.S LR7 {{ cr.last_batch }} batch ;;
    HALT ;;
