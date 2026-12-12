{# The neighbours require an unpacked input and four channels per output group. #}
{% macro element(looping, label) %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR5 1 ; INC LR2 1 {% if looping %}; INC LR3 1 ; BLT.S LR3 LR9 {{ label }}{% endif %} ;;
{% endmacro %}
{% macro group(n, tag) %}
{% for row in range(((4 * in0_d3 + 255) // 256) * 2) %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for slot in range(n) %}
{% for chunk in range((in0_d3 + 127) // 128) %}
{% set a = [row * 128, slot * in0_d3 + chunk * 128] | max %}
{% set b = [(row + 1) * 128, slot * in0_d3 + [in0_d3, (chunk + 1) * 128] | min] | min %}
{% if b > a %}
    SET LR11 LR8 ;;
{% if slot %}    INC LR11 {{ slot * in0_d2 * ((in0_d3 + 127) // 128) }} ;{% endif %}
{% if chunk %}    INC LR11 {{ chunk }} ;{% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    SET LR5 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; DEC LR5 1 ; SET LR9 CR0 ;;
{% if (a - slot * in0_d3) % 128 %}    INC LR5 {{ (a - slot * in0_d3) % 128 }} ;; {% endif %}
{% if a - row * 128 %}    INC LR2 {{ a - row * 128 }} ;; {% endif %}
    INC LR9 {{ b - a - 1 }} ;;
segment_{{ tag }}_{{ row }}_{{ slot }}_{{ chunk }}:
{% if b-a <= 32 %}
{% for i in range(b-a) %}{{ element(false, '') }}{% endfor %}
{% else %}
{{ element(true, 'segment_' ~ tag ~ '_' ~ row ~ '_' ~ slot ~ '_' ~ chunk) }}
{% endif %}
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail if row == 0 else cr.chlimit if row == 1 else cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    DEC LR4 1 ; SET LR13 CR0 ;;
batch:
    SET LR12 CR0 ; SET LR1 LR10 ;;
height:
    SET LR8 LR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if in0_d1 // 4 > 1 %}    INC LR7 {{ in0_d1 // 4 - 1 }} ;; {% endif %}
{% if in0_d1 // 4 %}
groups:
{{ group(4, 'full') }}
    ADD LR8 LR8 {{ cr.stride }} ;;
    ADD LR8 LR8 {{ cr.stride }} ;;
    ADD LR8 LR8 {{ cr.stride }} ;;
{% if in0_d1 // 4 > 1 %}
    ADD LR8 LR8 {{ cr.stride }} ; INC LR6 1 ; BLT.S LR6 LR7 groups ;;
{% else %}
    ADD LR8 LR8 {{ cr.stride }} ; INC LR6 1 ;;
{% endif %}
{% endif %}
{% if in0_d1 % 4 %}{{ group(in0_d1 % 4, 'tail') }}{% endif %}
    ADD LR1 LR1 {{ cr.groupstride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.heightlimit }} height ;;
    ADD LR10 LR10 {{ cr.batchstride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batchlimit }} batch ;;
    HALT ;;
