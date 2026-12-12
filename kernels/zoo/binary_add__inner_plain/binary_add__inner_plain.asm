{% set act = act_out0 | default('identity') %}
{% set pack = [1, 64 // out0_d0] | max %}
{% macro add_lane(step, finish) %}
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; {{ step }} {{ finish }} ;;
{% endmacro %}
{% macro packed_group(label, count, mask, repeat) %}
{% set store = 'ACTIVATE.QUANTIZE ' ~ act ~ ' ' ~ mask ~ '.L ' ~ cr.qf_out0 ~ '.L ' ~ cr.out0 ~ ' LR6' %}
{% if out0_d0 == 1 %}
    SET LR4 CR0 ; SET LR1 LR5 ; SET LR12 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR4 1 ; SET LR11 CR0 {% if count > 1 %}; INC LR12 {{ count - 2 }}{% endif %} ;;
{% if count > 1 %}
{{ label }}_item:
    {{ add_lane('ADD LR1 LR1 ' ~ cr.stride ~ ' ; INC LR11 1', '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR11 LR12 ' ~ label ~ '_item') }}
{% endif %}
    {{ add_lane('ADD LR5 LR1 ' ~ cr.stride, '; ' ~ store) }}
{% else %}
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR11 CR0 ;;
    INC LR12 {{ count - 1 }} ; DEC LR4 1 ;;
{{ label }}_item:
    SET LR1 LR5 ; SET LR13 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{{ label }}_depth:
    {{ add_lane('ADD LR1 LR1 ' ~ cr.plane ~ ' ; INC LR13 1', '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR13 ' ~ cr.depth_prefetch_limit ~ ' ' ~ label ~ '_depth') }}
    {{ add_lane('ADD LR5 LR5 ' ~ cr.stride ~ ' ; INC LR11 1', '; BLT.S LR11 LR12 ' ~ label ~ '_item') }}
    {{ store }} ;;
{% endif %}
    INC LR6 1 {% if repeat %}; INC LR10 1 ; BLT.S LR10 LR14 {{ label }}_group{% endif %} ;;
{% endmacro %}
channel:
    SET LR5 LR8 ; SET LR3 LR2 ; SET LR10 CR0 ;;
    INC LR3 128 ;;
{% if out0_d0 <= 128 %}
{% if out0_d1 >= pack %}
full_group:
    {{ packed_group('full', pack, cr.full, out0_d1 // pack > 1) }}
{% endif %}
{% if out0_d1 % pack %}
    {{ packed_group('tail', out0_d1 % pack, cr.tail, false) }}
{% endif %}
{% else %}
wide_item:
    SET LR1 LR5 ; SET LR11 CR0 ; SET LR12 CR0 ;;
{% for chunk in range((out0_d0 + 127) // 128) %}
    {% set n = [128, out0_d0 - 128 * chunk] | min %}
    SET LR4 CR0 ; INC LR12 {{ n - 1 }} ;;
    DEC LR4 1 ;;
wide_{{ chunk }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add_lane('ADD LR1 LR1 ' ~ cr.plane ~ ' ; INC LR11 1', '; BLT.S LR11 LR12 wide_' ~ chunk) }}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full if n == 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; INC LR12 1 ;;
{% endfor %}
    ADD LR5 LR5 {{ cr.stride }} ; INC LR10 1 ; BLT.S LR10 LR14 wide_item ;;
{% endif %}
    BLT.S LR7 {{ cr.last_channel }} next_channel ;;
    HALT ;;
next_channel:
    INC LR7 1 ; INC.MODP2 LR2 CR1 7 ;;
    BLT.S CR0 LR2 channel ;;
    INC LR8 1 ; B channel ;;
