{% set groups = in0_d3 // pack %}
{% set rem = in0_d3 % pack %}
{% macro packed(count) %}
{% if in0_d1 % 16 == 0 and count <= 32 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR4 CR0 ;;
{% for s in range(count) %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if s > 0 %}; INC LR4 {{ in0_d1 }} {% endif %};;
{% endfor %}
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    DEC LR4 1 ;;
slot_{{ caller_id }}:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
scalar_{{ caller_id }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR4 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.channel_end }} scalar_{{ caller_id }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.slot_end if caller_id == 'full' else cr.remainder_end }} slot_{{ caller_id }} ;;
{% endif %}
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
{% if in0_d1 <= 128 %}
plane:
{% if groups > 0 %}
    SET LR3 CR0 ;;
group_loop:
    {% set caller_id = 'full' %}{{ packed(pack) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_end }} group_loop ;;
{% endif %}
{% if rem %}
    {% set caller_id = 'tail' %}{{ packed(rem) }}
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.plane_end }} plane ;;
{% else %}
pixel_loop:
    SET LR3 CR0 ;;
chunk_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_end }} chunk_loop ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.pixel_end }} pixel_loop ;;
{% endif %}
    HALT ;;
