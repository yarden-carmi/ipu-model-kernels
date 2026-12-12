{# Transpose packed width pairs into packed channel rows. #}
{% set stride = (2 * in0_d2 + 127) // 128 %}
{% set plane = ((in0_d3 + 1) // 2) * stride %}
{% macro output_row(start, count, mask) %}
    SET LR7 {{ cr.high }} ; SET LR6 CR0 ; SET LR3 LR8 ;;
{% for block in range((count + 31) // 32) %}
{% for j in range(32) %}
{% set p = block * 32 + j %}
{% if p < count %}
{% set index = start + p %}
{% set ch = index // in0_d3 %}
{% set w = index % in0_d3 %}
{% set offset = ch * plane + (w // 2) * stride + ((w % 2) * in0_d2 // 128) %}
{% if offset > 255 %}
    INC LR3 255 ;;
{% endif %}
    INC LR3 {{ offset - 255 if offset > 255 else offset }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SET LR5 {% if (w % 2) * in0_d2 % 128 %}LR14{% else %}LR13{% endif %} ; SUB LR7 LR7 {{ cr.high }} ; SET LR3 LR8 ;;
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 CR0 ;;
chunk:
    SET LR13 CR0 ; SET LR11 CR0 ;;
height:
    ADD LR14 LR13 {{ cr.half }} ;;
{% for row in range((4 * in0_d3 + 127) // 128) %}
    {{ output_row(row * 128, [128, 4 * in0_d3 - row * 128] | min, cr.tail if loop.last else cr.active) }}
{% endfor %}
    SUB LR13 LR13 {{ cr.high }} ; INC LR11 1 ; BLT.S LR11 {{ cr.heightlast }} height ;;
    INC LR8 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.chunklast }} chunk ;;
    ADD LR8 LR8 {{ cr.batchadjust }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
