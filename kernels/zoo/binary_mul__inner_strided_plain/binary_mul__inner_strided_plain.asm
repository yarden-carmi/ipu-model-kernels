{% macro part(head, start, count) %}
{% set offset = head * out0_d3 + start %}
    SET LR4 CR11 ; SET LR5 CR12 ; SET LR6 CR11 ;;
    SET LR7 CR12 ; ADDBI LRD4 {{ (offset % 128) - (8-count) }} ; SET LR8 LR2 ;;
    ADDBI LRD6 {{ start - (8-count) }} ; INC LR8 {{ offset // 128 }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-count }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; DEC LR1 1 ; DEC LR15 1 ;;
batch:
{% for h in range(out0_d1) %}
    SET LR2 LR9 ; SET LR3 CR0 ;;
head_{{ h }}:
{% for i in range((out0_d3 + 7) // 8) %}
{% set start = i * 8 %}
{% set n = [8, out0_d3 - start] | min %}
{% set remain = 128 - ((h * out0_d3 + start) % 128) %}
{% if remain < n %}
{{ part(h, start, remain) }}
{{ part(h, start + remain, n - remain) }}
{% else %}
{{ part(h, start, n) }}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR2 LR2 {{ cr.blocks }} ; INC LR3 1 ;;
    BLT.S LR3 LR14 head_{{ h }} ;;
{% endfor %}
    ADD LR9 LR9 {{ cr.batch_gap }} ; INC LR10 1 ; BLT.S LR10 LR15 batch ;;
    HALT ;;
