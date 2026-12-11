{# Gather channels at each pixel, preserving the packed output row order. #}
{% set pack = [4, [1, 128 // in0_d1]|max]|min %}
{% macro gather(label, n, limit) %}
    SUB LR3 LR3 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ;;
{% if n <= 128 %}
{% if n > 1 %}
    SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; INC LR8 2 ;;
{% if n > 2 %}
{{ label }}_pipe:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ limit }} {{ label }}_pipe ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if n > 1 %}; ADDBI LRD6 1{% endif %} ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% if n > 1 %}
    SET LR8 CR0 ;;
{{ label }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; ADDBI LRD6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR8 1 ;;
    BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro pixel(label, n, limit) %}
    SET LR3 LR14 ;;
    {{ gather(label, n, limit) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
batch:
    SET LR14 LR15 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
{% if in0_d1 <= 128 %}
{% if in0_d2 // pack %}
group:
    SET LR6 CR0 ; SET LR7 CR0 ;;
{% for p in range(pack) %}
    {{ pixel('full_pixel_' ~ p, in0_d1, 'LR1') }}
{% if p != pack - 1 %}    ADDBI LRD6 1 ;{% endif %} INC LR12 1 ; ADDBI LRD4 1 ;;
    BLT.S LR12 {{ cr.lanes }} nowrap_{{ p }} ;;
    SET LR12 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
nowrap_{{ p }}:
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.full_groups }} group ;;
{% endif %}
{% if in0_d2 % pack %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
{% for p in range(in0_d2 % pack) %}
    {{ pixel('tail_pixel_' ~ p, in0_d1, 'LR1') }}
{% if p != (in0_d2 % pack) - 1 %}    ADDBI LRD6 1 ;{% endif %} ADDBI LRD4 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tailmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% else %}
wide_pixel:
    SET LR3 LR14 ; SET LR13 CR0 ;;
wide_group:
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {{ gather('wide_gather', 128, 'LR1') }}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR13 1 ; ADD LR3 LR3 {{ cr.chunks }} ;;
    BLT.S LR13 {{ cr.channel_groups }} wide_group ;;
{% if in0_d1 % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ (in0_d1 - 1) % 128 }} ;;
    {{ gather('wide_tail_gather', in0_d1 % 128, 'LR13') }}
    ACTIVATE.QUANTIZE identity {{ cr.channel_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR9 1 ; INC LR12 1 ; ADDBI LRD4 1 ;;
    BLT.S LR12 {{ cr.lanes }} wide_nowrap ;;
    SET LR12 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
wide_nowrap:
    BLT.S LR9 {{ cr.width }} wide_pixel ;;
{% endif %}
    ADD LR15 LR15 {{ cr.batch_stride }} ; INC LR11 1 ;;
    BLT.S LR11 LR10 batch ;;
    HALT ;;
