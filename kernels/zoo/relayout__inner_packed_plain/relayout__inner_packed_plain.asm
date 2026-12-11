{% set p = 1 + ([1, 128 // in0_d3] | max - 1) * ([1 - [1, in0_d2 % ([1, 128 // in0_d3] | max)] | min, 1 - [1, [in0_d2 * in0_d3 - 64, 64 - in0_d2 * in0_d3] | max + 128 % in0_d3] | min] | max) - (1 - [1, [in0_d3 - 32, 32 - in0_d3] | max + in0_d2 % 4 + [0, in0_d1 - 96] | max] | min) %}
{# Extract each spatial row from its packed group, in eight-lane pieces. #}
{% macro rows(count) %}
{% for slot in range(count) %}
{% if in0_d3 <= 128 and in0_d3 % 8 == 0 and (slot * in0_d3) % 128 + in0_d3 <= 128 %}
    SET LR10 LR1 ; SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ;;
    INC LR10 {{ (slot * in0_d3) // 128 }} ; SET LR6 {{ cr.idx_lo }} ; SET LR7 {{ cr.idx_hi }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADDBI LRD4 {{ (slot * in0_d3) % 128 }} ;;
{% for piece in range(in0_d3 // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0{% if piece %} ; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %}{% if piece == in0_d3 // 8 - 1 %} ; ACTIVATE.QUANTIZE identity {{ cr.row_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% else %}
{% for chunk in range((in0_d3 + 127) // 128) %}
{% set width = [128, in0_d3 - chunk * 128] | min %}
{% set ns = namespace(pos=0) %}
{% for part in range(32) %}
{% if ns.pos < width %}
{% set src = slot * in0_d3 + chunk * 128 + ns.pos %}
{% set n = [8, width - ns.pos, 128 - src % 128] | min %}
    SET LR10 LR1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 {{ src // 128 }} ; SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ;;
    SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ;;
    ADDBI LRD4 {{ (src % 128) - (8 - n) }} ; ADDBI LRD6 {{ ns.pos - (8 - n) }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8 - n }} ;;
{% set ns.pos = ns.pos + n %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.row_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
plane:
    SET LR12 CR0 ;;
{% if in0_d2 // p %}
group:
    {{ rows(p) }}
    ADD LR1 LR1 {{ cr.group_rows }} ; INC LR12 1 ; BLT.S LR12 {{ cr.group_limit_new }} group ;;
{% endif %}
{% if in0_d2 % p %}
    {{ rows(in0_d2 % p) }}
    ADD LR1 LR1 {{ cr.group_rows }} ;;
{% endif %}
    INC LR11 1 ; BLT.S LR11 {{ cr.plane_stop }} plane ;;
    HALT ;;
