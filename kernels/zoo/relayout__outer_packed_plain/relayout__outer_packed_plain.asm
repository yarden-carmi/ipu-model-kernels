{# Gather pairs of spatial pixels from the packed channel-lane input. #}
{% set C = in0_d1 %}
{% set W = in0_d3 %}
{% set H = in0_d2 %}
{% set P = [1, 128 // W] | max %}
{% set step = (2*C + 127)//128 %}
{% set segments = [] %}
{% for c in range(C) %}
  {% if c == 0 or c % 128 == 0 or (c+C) % 128 == 0 %}
    {% set ignored = segments.append(c) %}
  {% endif %}
{% endfor %}
{% set ignored = segments.append(C) %}

{% macro pair(tag, loop=false) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.input_step}} ; LD.MULT R0 LR13 {{cr.in0}} ;;
    MULT.EE LR11 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR13 LR13 {{cr.input_step}} {% if loop %}; INC LR9 1 ; BLT.S LR9 {{cr.pair_limit}} pair_{{tag}}{% endif %} ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% endmacro %}
{% macro output_group(tag, slots, ds) %}
    SET LR8 CR0 ; SET LR6 CR0 ;; DEC LR8 1 ;;
slots_{{tag}}:
{% if W // 2 > 32 %}
    SET LR9 CR0 ;;
{% endif %}
    LD.MULT R0 LR7 {{cr.in0}} ;;
{% if W // 2 > 32 %}
pair_{{tag}}:
    {{pair(tag, true)}}
{% else %}
{% for i in range(W // 2) %}
    {{pair(tag)}}
{% endfor %}
{% endif %}
{% if W % 2 %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.input_step}} ; ADD LR13 LR13 {{cr.input_step}} ;;
{% endif %}
{% if slots > 1 %}
    INC LR6 1 ; BLT.S LR6 LR15 slots_{{tag}} ;;
{% endif %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}

{% macro segment(start, end, tag) %}
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR5 CR0 ;;
    INC LR3 {{start % 128}} ; INC LR11 {{(start+C)%128}} ;;
{% if end-start > 1 %}
    SET LR4 CR0 ;; INC LR4 {{end-start-1}} ;;
{% endif %}
channel_{{tag}}:
    SET LR7 LR10 ; SET LR13 LR10 ;;
    INC LR7 {{start//128}} ; INC LR13 {{(start+C)//128}} ;;
{% if H // P %}
    SET LR12 CR0 ; SET LR15 CR0 ;; INC LR15 {{P-1}} ;;
{% if H // P > 1 %}
    SET LR1 CR0 ;; INC LR1 {{H//P-1}} ;;
{% endif %}
group_{{tag}}:
    {{output_group(tag ~ 'f', P, cr.output_full)}}
{% if H // P > 1 %}
    INC LR12 1 ; BLT.S LR12 LR1 group_{{tag}} ;;
{% endif %}
{% endif %}
{% if H % P %}
    SET LR15 CR0 ;; INC LR15 {{H%P-1}} ;;
    {{output_group(tag ~ 't', H%P, cr.output_tail)}}
{% endif %}
    INC LR3 1 ; INC LR11 1 ; INC LR5 1 {% if end-start > 1 %}; BLT.S LR5 LR4 channel_{{tag}}{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;; DEC LR2 1 ;;
    SET LR14 CR0 ;;
batch:
{% for i in range(segments|length - 1) %}
    {{segment(segments[i], segments[i+1], 's' ~ i)}}
{% endfor %}
    ADD LR10 LR10 {{cr.input_batch}} ; INC LR14 1 ;;
{% if in0_d0 > 1 %}
    SET LR1 CR0 ;; INC LR1 {{in0_d0}} ;;
    BLT.S LR14 LR1 batch ;;
{% endif %}
    HALT ;;
