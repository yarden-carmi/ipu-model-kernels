{# Gather spatial elements from the channel-lane producer into packed rows. #}
{% macro group(n, tag) %}
    SET LR2 LR10 ;;
{% for row in range(((9 * in0_d3 + 511) // 512) * 4) %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
{% set a = row * 128 %}
{% set b = [a + 128, n * in0_d3]|min %}
{% if b > a %}
    SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.widthstep }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if b - a > 1 %}
    INC LR4 {{ b - a - 2 }} ;;
gather_{{ tag }}_{{ row }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR2 LR2 {{ cr.widthstep }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADDBI LRD8 1 ; INC LR3 1 ; BLT.S LR3 LR4 gather_{{ tag }}_{{ row }} ;;
{% endif %}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ (cr.active if b - a == 128 else (cr.zero if b <= a else (cr.regular_mask if n == 9 else cr.final_mask))) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
    SET LR10 LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; DEC LR1 1 ;;
batch:
    SET LR11 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR10 LR12 ; SET LR13 CR0 ;;
{% if in0_d2 >= 9 %}
{% if in0_d2 // 9 <= 8 and in0_d3 <= 128 %}
{% for g in range(in0_d2 // 9) %}
    {{ group(9, 'full' ~ g) }}
{% endfor %}
{% else %}
group_loop:
    {{ group(9, 'full') }}
    INC LR13 1 ; BLT.S LR13 {{ cr.group_limit }} group_loop ;;
{% endif %}
{% endif %}
{% if in0_d2 % 9 %}
    {{ group(in0_d2 % 9, 'tail') }}
{% endif %}
    ADDBI LRD6 1 ; INC LR11 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.channel_limit }} next_channel ;;
    B batch_end ;;
next_channel:
    {% if in0_d1 > 128 %}
    SET LR4 CR0 ;;
    INC LR4 128 ;;
    BLT.S LR11 LR4 channel ;;
    SET LR11 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR12 1 ;;
    {% endif %}
    B channel ;;
batch_end:
    ADD LR12 LR12 {{ cr.batch_advance }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_last }} batch ;;
    HALT ;;
