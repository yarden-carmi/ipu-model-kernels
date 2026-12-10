{% set pack = [1, 128 // in0_d3] | max %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set chunks = (pack * in0_d3 + 127) // 128 %}
{# LR2 trails the load pointer LR4 by a row; both addresses see the increments.
   The scalar is lane zero of its own row and shares the activation QF. #}
{% macro row(ds, next=true, control='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    ; INC LR2 1 ; INC LR4 1 {% if next %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %} {{ control }} ;;
{% endmacro %}
{% macro group(tag, ds, next, control='') %}
    {% if chunks > 32 %}
    SET LR5 CR0 ;;
chunk_{{ tag }}:
    {{ row(cr.full ~ '.L', true, '; INC LR5 1 ; BLT.S LR5 LR6 chunk_' ~ tag) }}
    {% else %}
    {% for c in range(chunks - 1) %}
    {{ row(cr.full ~ '.L') }}
    {% endfor %}
    {% endif %}
    {{ row(ds, next, control) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR1 CR0 ;;
    SET LR9 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    {% if chunks > 32 %}
    SET LR6 {{ cr.chunks_before_tail }} ;;
    DEC LR6 1 ;;
    {% endif %}
batch:
    SET LR3 CR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {% if groups * chunks <= 32 %}
    {% for g in range(groups - 1) %}
    {{ group('regular', cr.regular ~ '.L', true) }}
    {% endfor %}
    {% elif groups > 1 %}
    SET LR8 {{ cr.groups_before_last }} ;;
    DEC LR8 1 ;;
regular_group:
    {{ group('regular', cr.regular ~ '.L', true, '; INC LR7 1 ; BLT.S LR7 LR8 regular_group') }}
    {% endif %}
    {{ group('tail', cr.tail ~ '.L', false, '; INC LR3 1') }}
    INC LR1 1 ; BLT.S LR3 {{ cr.inner }} channel ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.in0_d0 }} batch ;;
    HALT ;;
