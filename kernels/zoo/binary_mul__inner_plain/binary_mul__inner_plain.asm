{% macro chunk(src, dst, channel, row, load) %}
{% if load %}
    SET LR13 LR5 ; SET LR12 CR0 ; SET LR14 CR0 ;;
{% for k in range(channel) %}
    ADD LR13 LR13 {{ cr.channel_stride }} ;;
{% endfor %}
{% if row %}
    INC LR13 {{ row }} ;;
{% endif %}
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR12 ;;
    SET LR0 {{ cr.indices_lo }} ; SET LR1 {{ cr.indices_hi }} ;;
{% if src %}
    ADDBI LRD0 {{ src }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR12 {{ cr.scale }} 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0
{% if not load %}    ; ADDBI LRD0 8
{% endif %}
{% if dst %}    ; ADDBI LRD2 8
{% endif %}    ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR11 CR0 ; SET LR10 CR0 ;;
group:
    SET LR5 LR4 ; SET LR9 CR0 ; SET LR6 LR11 ;;
    DEC LR6 1 ;;
pixel:
{% if out0_d3 % 128 == 0 %}
    SET LR13 LR5 ; SET LR14 CR0 ; SET LR12 CR0 ;;
{% for ch in range(4) %}
    SET LR15 CR0 ;;
channel_{{ ch }}:
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR12 ; SET LR0 {{ cr.indices_lo }} ; SET LR1 {{ cr.indices_hi }} ;;
    SET LR2 {{ cr.indices_lo }} ; SET LR3 {{ cr.indices_hi }} ;;
{% for j in range(16) %}
    MULT.RC.VE LR12 {{ cr.scale }} 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if j %}; ADDBI LRD0 8 ; ADDBI LRD2 8{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR13 1 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.chunks }} channel_{{ ch }} ;;
{% if ch < 3 %}
    ADD LR13 LR13 {{ cr.channel_stride }} ;;
    DEC LR13 {{ out0_d3 // 128 }} ;;
{% endif %}
{% endfor %}
{% else %}
{% for outrow in range((4 * out0_d3 + 127) // 128) %}
    SET LR2 {{ cr.indices_lo }} ; SET LR3 {{ cr.indices_hi }} ;;
{% for j in range(16) %}
{% set p = outrow * 128 + j * 8 %}
{% if p < 4 * out0_d3 %}
{% set ch = p // out0_d3 %}
{% set x = p % out0_d3 %}
{{ chunk(x % 128, j * 8, ch, x // 128, j == 0 or x % 128 == 0 or x == 0) }}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if outrow == (4 * out0_d3 + 127) // 128 - 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endif %}
    INC LR5 {{ (in0_d3 + 127) // 128 }} ; INC LR9 1 ; ADD LR6 LR6 {{ cr.output_skip }} ;;
    BLT.S LR9 {{ cr.height }} pixel ;;
    ADD LR4 LR4 {{ cr.channel_stride }} ;;
    ADD LR4 LR4 {{ cr.channel_stride }} ;;
    ADD LR4 LR4 {{ cr.channel_stride }} ;;
    ADD LR4 LR4 {{ cr.channel_stride }} ; INC LR10 1 ; INC LR11 {{ (4 * out0_d3 + 127) // 128 }} ;;
    BLT.S LR10 {{ cr.groups }} group ;;
    HALT ;;
