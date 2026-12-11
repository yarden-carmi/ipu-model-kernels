{% set widths = in0_d3 // 4 %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro scatter() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7
{%- endmacro %}
{% macro pixel(w, chunk, count) %}
    {% set end_pixel = chunk == chunks - 1 %}
    {% set end_height = end_pixel and w == widths - 1 %}
    {% if count > 1 %}
    {{ scatter() }} ; ADD LR6 LR6 {{ cr.height }} ; LD.MULT R0 LR6 {{ cr.in0 }}{% if count > 32 %} ; SET LR7 CR0{% endif %} ;;
    {% if count <= 32 %}
    {% for i in range(count - 2) %}
    {{ scatter() }} ; ADDBI LRD4 1 ; ADD LR6 LR6 {{ cr.height }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% endfor %}
    {% else %}
gather_{{w}}_{{chunk}}:
    {{ scatter() }} ; ADDBI LRD4 1 ; ADD LR6 LR6 {{ cr.height }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR7 1 ; BLT.S LR7 {{ cr.channels_minus_one if chunk == 0 else cr.channels_tail_minus_one }} gather_{{w}}_{{chunk}} ;;
    {% endif %}
    {% endif %}
    {{ scatter() }} ; {% if count > 1 %}ADDBI LRD4 1 ;{% endif %} INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; {% if end_height %}INC LR8 1{% elif end_pixel %}SET LR6 LR8{% else %}ADD LR6 LR6 {{ cr.height }}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_last if count < 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR5 CR0
    {%- if end_pixel and not end_height %} ; ADDBI LRD2 4{% endif %}
    {%- if end_height %} ; ADDBI LRD2 {{ -4 * (widths - 1) }} ; SET LR6 LR8{% endif %}
    ; LD.MULT R0 LR6 {{ cr.in0 }}
    {%- if end_height %} ; BLT.S LR8 {{ cr.height }} height_loop{% endif %} ;;
{% endmacro %}
    DEC LR1 1 ; SET LR9 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
height_loop:
{% for w in range(widths) %}
{% for chunk in range(chunks) %}
    {{ pixel(w, chunk, [128, in0_d1 - 128*chunk] | min) }}
{% endfor %}
{% endfor %}
    INC LR9 1 ; ADDBI LRD2 1 ; BLT.S LR9 {{ cr.batch_minus_one }} batch ;;
    HALT ;;
