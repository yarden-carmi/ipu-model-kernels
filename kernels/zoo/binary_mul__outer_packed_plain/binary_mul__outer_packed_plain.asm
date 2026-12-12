{% macro pixel(p, tag) %}
{% for c in range((in0_d1 + 127) // 128) %}
{% set off = p * in0_d1 + c * 128 %}
{% set shift = off % 128 %}
    SET LR4 LR2 ; SET LR8 CR0 ; SET LR1 CR0 ;;
    INC LR4 {{ off // 128 }} ; INC LR8 {{ (shift // 16) * 16 }} ; INC LR1 {{ c }} ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR9 ;;
{% if shift % 16 == 0 %}
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
    ADDBI LRD10 {{ shift % 16 }} ; INC LR1 {{ [128, in0_d1 - c * 128] | min - 1 }} ;;
scalar_{{ tag }}_{{ p }}_{{ c }}:
    MULT.RC.VE LR8 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ;;
    ADDBI LRD10 1 ; ADDBI LRD12 1 ; INC LR7 1 ; BLT.S LR7 LR1 scalar_{{ tag }}_{{ p }}_{{ c }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if c == (in0_d1 + 127) // 128 - 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; SET LR9 {{ cr.lane128 }} ; DEC LR3 1 ;;
row:
    SET LR5 CR0 ;;
{% if in0_d3 // 2 > 0 %}
group:
    {{ pixel(0, 'group') }}
    {{ pixel(1, 'group') }}
    INC LR2 {{ (2 * in0_d1 + 127) // 128 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.group_limit }} group ;;
{% endif %}
{% if in0_d3 % 2 %}
    {{ pixel(0, 'tail') }}
    INC LR2 {{ (2 * in0_d1 + 127) // 128 }} ;;
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.width }} row ;;
    HALT ;;
