{% set plane = out0_d2 * out0_d3 %}
{% set rows = out0_d0 * out0_d1 * ((plane + 127) // 128) %}
{% macro start_stream() %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endmacro %}
{% macro stream_row(mask, prefetch, next_plane_row='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {% if prefetch %}INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; {% if next_plane_row %}B {{ next_plane_row }}{% else %}BLT.S LR5 {{ cr.fast_limit }} fast_row{% endif %}{% else %}HALT{% endif %} ;;
{% endmacro %}
{% if plane % 128 == 0 or plane <= 128 %}
{# A single padded row per plane uses the tail mask on every iteration. #}
{% set mask = 'CR15.L' if plane % 128 == 0 else cr.tail ~ '.L' %}
    {{ start_stream() }}
{% if rows > 1 %}
fast_row:
    {{ stream_row(mask, true) }}
{% endif %}
    {{ stream_row(mask, false) }}
{% else %}
{# Reuse the fork's single-register load pipeline for planes with a tail. #}
    {{ start_stream() }}
    SET LR3 {{ cr.plane_rows }} ;;
loop:
    DEC LR3 1 ;;
    BEQ LR3 CR0 tail ;;
    {{ stream_row('CR15.L', true, 'loop') }}
tail:
    BEQ LR5 {{ cr.last }} final_tail ;;
    SET LR3 {{ cr.plane_rows }} ;;
    {{ stream_row(cr.tail ~ '.L', true, 'loop') }}
final_tail:
    {{ stream_row(cr.tail ~ '.L', false) }}
{% endif %}
