{% macro part(src, dst, count) %}
    SET LR4 CR11 ; SET LR5 CR12 ; SET LR6 CR11 ;;
    SET LR7 CR12 ; ADDBI LRD4 {{ (src % 128) - (8-count) }} ; SET LR8 LR9 ;;
    ADDBI LRD6 {{ (dst % 128) - (8-count) }} ; INC LR8 {{ src // 128 }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-count }} ;;
{% endmacro %}
{% macro spatial(slot) %}
{% for block in range((4 * out0_d3 + 127) // 128) %}
{% for h in range(out0_d1) %}
{% for i in range((out0_d3 + 7) // 8) %}
{% set dst = h * out0_d3 + i * 8 %}
{% set src = slot * in0_d2 + dst %}
{% set count = [8, out0_d3 - i * 8] | min %}
{% for j in range(count) %}
{% if (j == 0 or (src+j)%128 == 0 or (dst+j)%128 == 0) and (dst+j)//128 == block %}
{% set n = [count-j, 128-(src+j)%128, 128-(dst+j)%128] | min %}
{{ part(src+j, dst+j, n) }}
{% endif %}
{% endfor %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full if block < (out0_d1 * out0_d3 - 1) // 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ; DEC LR14 2 ;;
    DEC LR15 1 ;;
batch:
    SET LR3 CR0 ;;
pair:
{{ spatial(0) }}
{% if in0_d1 > 1 %}
{{ spatial(1) }}
{% endif %}
    ADD LR9 LR9 {{ cr.batch_gap }} ; INC LR3 2 ; BLT.S LR3 LR14 pair ;;
    INC LR10 1 ; BLT.S LR10 LR15 batch ;;
    HALT ;;
