{# Transpose width lanes into channel lanes, gathering one channel per word. #}
{% macro channels(count, tag, limit) %}
    SET LR4 LR8 ; SET LR5 LR12 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
{% if count > 1 %}
gather_{{ tag }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; ADD LR4 LR4 {{ cr.stride }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR5 {{ limit }} gather_{{ tag }} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; ADD LR8 LR4 {{ cr.stride }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if count < 128 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro pixels(count, tag, limit) %}
    SET LR3 CR0 ;;
pixel_{{ tag }}:
    SET LR8 LR1{% if in0_d1 // 128 %} ; SET LR9 CR0{% endif %} ;;
{% if in0_d1 // 128 %}
channel_{{ tag }}:
    {{ channels(128, tag ~ '_full', cr.gather_full) }}
    INC LR9 1 ; BLT.S LR9 LR15 channel_{{ tag }} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ channels(in0_d1 % 128, tag ~ '_tail', 'LR11') }}
{% endif %}
{% if count > 1 %}
    INC LR3 1 ; BLT.S LR3 {{ limit }} pixel_{{ tag }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; DEC LR2 1 ;;
plane:
{% if in0_d3 // 128 %}
    SET LR10 CR0 ;;
width:
    {{ pixels(128, 'full', cr.pixel_full) }}
    INC LR1 1 ; INC LR10 1 ; BLT.S LR10 LR14 width ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ pixels(in0_d3 % 128, 'tail', 'LR13') }}
    INC LR1 1 ;;
{% endif %}
    ADD LR1 LR1 {{ cr.plane_skip }} ; INC LR7 1 ; BLT.S LR7 {{ cr.planes_last }} plane ;;
    HALT ;;
