{% if broadcast == 'col' and in0_d1 in [96, 120] %}
{% macro pixel(p, tag) %}
    SET LR4 LR2 ; SET LR8 CR0 ;;
    INC LR4 {{ (p * in0_d1) // 128 }} ; INC LR8 {{ ((p * in0_d1) % 128) // 16 * 16 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR9 ;;
{% if (p * in0_d1) % 16 == 0 %}
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
    ADDBI LRD10 8 ; INC LR1 {{ in0_d1 - 1 }} ;;
scalar_{{ tag }}_{{ p }}:
    MULT.RC.VE LR8 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ;;
    ADDBI LRD10 1 ; ADDBI LRD12 1 ; INC LR7 1 ; BLT.S LR7 LR1 scalar_{{ tag }}_{{ p }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; SET LR9 {{ cr.lane128 }} ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
colrow:
    SET LR5 CR0 ;;
{% if in0_d3 // 4 > 0 %}
colgroup:
    {% for p in range(4) %}{{ pixel(p, 'group') }}{% endfor %}
    INC LR2 {{ (4 * in0_d1 + 127) // 128 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.group_limit }} colgroup ;;
{% endif %}
{% for p in range(in0_d3 % 4) %}{{ pixel(p, 'tail') }}{% endfor %}
{% if in0_d3 % 4 %}    INC LR2 {{ (4 * in0_d1 + 127) // 128 }} ;;
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.width }} colrow ;;
    HALT ;;
{% elif broadcast == 'none' %}
    SET LR0 CR0 ; SET LR2 CR0 ; DEC LR3 1 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BLT.S LR3 {{ cr.stream_limit }} stream ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR3 1 ; SET LR8 CR0 ; SET LR9 {{ cr.lane128 }} ;;
    SET LR10 CR0 ;;
pixel:
    SET LR4 CR0 ;;
channel:
{% if broadcast == 'none' %}
    SET LR1 LR2 ;;
{% elif broadcast == 'col' %}
    SET LR1 LR4 ;;
{% elif broadcast == 'row' %}
    SET LR1 LR5 ;;
{% else %}
    SET LR1 CR0 ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if broadcast == 'col' and in0_d1 == 288 %}
    INC LR2 1 ;; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR9 ;; DEC LR2 1 ;;
{% endif %}
    MULT.RC.{% if broadcast == 'row' or broadcast == 'scalar' %}VE LR0 LR0{% else %}VV {% if broadcast == 'col' and in0_d1 == 288 %}LR8{% else %}LR0{% endif %} R0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR3 1 ;;
{% if in0_d1 % 128 != 0 and in0_d1 > 128 %}
    BEQ LR4 {{ cr.channel_limit }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; B channel ;;
last_chunk:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
{% if broadcast == 'row' %}
    INC LR5 1 ;;
{% endif %}
{% if broadcast == 'col' and in0_d1 == 288 %}
    INC LR6 1 ; INC LR7 1 ; INC LR8 32 ; BLT.S LR7 {{ cr.pack_limit }} partial_pixel ;;
    SET LR7 CR0 ; SET LR8 CR0 ; B next_pixel ;;
partial_pixel:
    DEC LR2 1 ;;
next_pixel:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.width }} same_row ;;
    SET LR10 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR2 3 ;;
same_row:
    BLT.S LR6 {{ cr.pixel_limit }} pixel ;;
{% else %}
    INC LR6 1 ; BLT.S LR6 {{ cr.pixel_limit }} pixel ;;
{% endif %}
    HALT ;;
{% endif %}
