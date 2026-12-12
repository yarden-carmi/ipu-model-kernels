{# The mandated neighboring layouts require a gather across width. #}
{% macro gather(tag, limit, mask, repeat) %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
{{ tag }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.stride }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 {{ limit }} {{ tag }} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 {% if repeat %}; INC LR6 1 ; BLT.S LR6 LR7 full_chunk{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR13 CR0 ;;
    DEC LR9 1 ;;
outer:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR5 LR13 ; SET LR8 CR0 ;;
height:
    ADD LR1 LR8 LR11 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d2 // 128 %}
full_chunk:
    {{ gather('full_element', 'LR14', cr.full, true) }}
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail_element', 'LR4', cr.tail, false) }}
{% endif %}
    INC LR10 1 ; INC LR12 1 ; ADD LR5 LR5 {{ cr.in0_d0 }} ;;
    BLT.S LR5 {{ cr.fullcount }} no_lane_carry ;;
    DEC LR5 128 ; INC LR11 1 ;;
no_lane_carry:
    BLT.S LR12 LR15 no_group_carry ;;
    SET LR12 CR0 ; SET LR11 CR0 ; ADD LR8 LR8 {{ cr.groupstride }} ;;
    SET LR5 LR13 ;;
no_group_carry:
    BLT.S LR10 {{ cr.lim1 }} height ;;
    INC LR13 1 ; BLT.S LR13 {{ cr.lim0 }} outer ;;
    HALT ;;
