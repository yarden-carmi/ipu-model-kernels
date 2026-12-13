{% if in0_d0 == 1 and in0_d2 in [7, 14] and in0_d3 in [7, 14] and broadcast == 'col' %}
{% macro pixel(offset, first) %}
    ADD LR1 LR4 LR7 ;;
{% for part in range(offset // 255) %}
    INC LR1 255 ;;
{% endfor %}
    INC LR1 {{ offset % 255 }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 {% if not first %}; ADDBI LRD10 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
channel_gather:
    SET LR7 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ (in0_d3 - 1) // 4 - 1 }} ;;
{% macro group(width, ds) %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
{% for x in range(width) %}
    ADD LR1 LR4 LR7 ;;
    INC LR1 {{ x * ((in0_d1 + 127) // 128) }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for y in range(in0_d2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 {% if not (x == 0 and y == 0) %}; ADDBI LRD10 1{% endif %}{% if not loop.last %} ; INC LR1 {{ in0_d3 * ((in0_d1 + 127) // 128) }} ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% if in0_d3 > 4 %}
gather_group:
    {{ group(4, cr.group_count) }}
    INC LR7 {{ 4 * ((in0_d1 + 127) // 128) }} ; INC LR3 1 ; BLT.S LR3 LR15 gather_group ;;
{% endif %}
    {{ group((in0_d3 - 1) % 4 + 1, cr.full_tail) }}
    BEQ LR5 LR12 gather_next_block ;;
    ADDBI LRD8 1 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR13 channel_gather ;;
    HALT ;;
gather_next_block:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR5 CR0 ;;
    INC LR4 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BLT.S LR6 LR13 channel_gather ;;
    HALT ;;
{% elif broadcast in ['col', 'none'] %}
{% set blocks = (in0_d1 + 127) // 128 %}
{% macro group2(width, tag) %}
{% set total = width * in0_d2 %}
{% for row in range((total + 127) // 128) %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
{% for x in range(width) %}
{% set start = [0, row * 128 - x * in0_d2] | max %}
{% set end = [in0_d2, (row + 1) * 128 - x * in0_d2] | min %}
{% if end > start %}
    ADD LR1 LR4 LR7 ; SET LR14 CR0 ;;
{% set offset = (start * in0_d3 + x) * blocks %}
{% for p in range(offset // 255) %}    INC LR1 255 ;;
{% endfor %}
    INC LR1 {{ offset % 255 }} ;;
{% for p in range((end - start - 1) // 255) %}    INC LR14 255 ;;
{% endfor %}
    INC LR14 {{ (end - start - 1) % 255 }} ;;
seg_{{tag}}_{{row}}_{{x}}:
{% if broadcast == 'none' %}    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR1 {{ in0_d3 * blocks }} ;;
    ADDBI LRD10 1 ; DEC LR14 1 ; BNE LR14 CR0 seg_{{tag}}_{{row}}_{{x}} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.full if (row + 1) * 128 <= total else cr.group_count) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
{% if broadcast == 'col' %}    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
{% endif %}
channel2:
    SET LR7 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
{% for p in range(((in0_d3 - 1) // 4 - 1) // 255) %}    INC LR15 255 ;;
{% endfor %}
    INC LR15 {{ ((in0_d3 - 1) // 4 - 1) % 255 }} ;;
{% if in0_d3 > 4 %}
group2_loop:
    {{ group2(4, 'full') }}
    INC LR7 {{ 4 * blocks }} ; INC LR3 1 ; BLT.S LR3 LR15 group2_loop ;;
{% endif %}
    {{ group2((in0_d3 - 1) % 4 + 1, 'tail') }}
    BEQ LR5 LR12 next2 ;;
    ADDBI LRD8 1 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR13 channel2 ;;
    HALT ;;
next2:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR5 CR0 ;;
    INC LR4 1 ; INC LR6 1 ;
{% if broadcast == 'col' %}    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;{% endif %}
    BLT.S LR6 LR13 channel2 ;;
    HALT ;;
{% elif broadcast == 'unused_none' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; BLT.S LR2 LR14 loop ;;
    HALT ;;
{% else %}
{% if in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
single_channel_block:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR14 single_channel_block ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
spatial:
{% for c in range((in0_d1 + 127) // 128) %}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.last_tail if loop.last else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
{% endfor %}
    SET LR3 CR0 ; BLT.S LR2 LR15 spatial ;;
    HALT ;;
{% endif %}
{% endif %}
