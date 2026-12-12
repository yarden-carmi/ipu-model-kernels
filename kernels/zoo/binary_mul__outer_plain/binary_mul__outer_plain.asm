{# Traverse one channel chunk at a time, retaining its scale across pixels. #}
{% macro load() -%}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.chunks }}
{%- endmacro %}
{% macro row(ds, more, step='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR3 LR3 {{ cr.chunks }} {% if more %}; {{ load() }}{% endif %} {{ step }} ;;
{% endmacro %}
{% macro group(ds, tag) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SUB LR2 LR1 {{ cr.chunks }} ; SUB LR3 LR1 {{ cr.chunks }} ; SET LR5 {{ cr.pixel_loop_limit }} ;;
    {{ load() }} ;;
    {% if in0_d0 * in0_d2 * in0_d3 > 1 %}
{{ tag }}_pixels:
    {{ row(ds, true, '; DEC LR5 1 ; BLT.S CR0 LR5 ' ~ tag ~ '_pixels') }}
    {% endif %}
    {{ row(ds, false, '; INC LR1 1') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
{% if in0_d1 > 128 %}
full_chunk:
    {{ group(cr.full, 'full') }}
    BLT.S LR1 {{ cr.last_chunk }} full_chunk ;;
{% endif %}
    {{ group(cr.tail, 'tail') }}
    HALT ;;
