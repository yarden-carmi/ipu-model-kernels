{% macro segment(start, count, slot, tag) %}
    SET LR1 LR8 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{ count }} ;;
{% set offset = start * ((in0_d3 + 127) // 128) %}
{% for i in range((offset + 254)//255) %}
    INC LR1 {{ [255, offset - i*255]|min }} ;;
{% endfor %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{{ tag }}:
    MULT.EE LR{{ 3 if slot == 0 else 9 }} CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR1 LR1 {{ cr.stride }} ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BLT.S LR5 LR6 {{ tag }} ;;
{% endmacro %}
{% macro pair(odd, tag) %}
{% set h = in0_d2 %}
{% set total = h if odd else 2*h %}
{% for row in range((2*h + 127)//128) %}
{% set begin = row*128 %}
{% set end = [begin+128, total]|min %}
{% if begin < end %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% if begin < h %}
{% set e = [end,h]|min %}
    {{ segment(begin, e-begin, 0, tag ~ '_' ~ row ~ '_a') }}
{% endif %}
{% if end > h %}
{% set s = [begin,h]|max %}
    {{ segment(s-h, end-s, 1, tag ~ '_' ~ row ~ '_b') }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.odd_tail if odd and end == total else (cr.group_tail if not odd and end == total else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR7 CR0 ;;
plane:
{% for chunk in range((in0_d3 + 127)//128) %}
    SET LR3 CR0 ; SET LR9 CR1 ; SET LR10 CR0 ;;
    INC LR10 {{ ([128,in0_d3-chunk*128]|min)//2*2 }} ;;
{% if [128,in0_d3-chunk*128]|min >= 2 %}
pair_{{ chunk }}:
    {{ pair(false, 'p' ~ chunk) }}
    INC LR3 2 ; INC LR9 2 ;;
    BLT.S LR3 LR10 pair_{{ chunk }} ;;
{% endif %}
{% if ([128,in0_d3-chunk*128]|min) % 2 %}
    {{ pair(true, 'o' ~ chunk) }}
{% endif %}
    INC LR8 1 ;;
{% endfor %}
    ADD LR8 LR8 LR11 ; INC LR7 1 ; BLT.S LR7 LR12 plane ;;
    HALT ;;
