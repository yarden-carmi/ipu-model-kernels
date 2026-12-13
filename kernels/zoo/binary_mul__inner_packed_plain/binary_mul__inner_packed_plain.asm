{% if broadcast == 'row' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
row_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR1 LR10 row_continue ;;
    SET LR1 CR0 ;;
row_continue:
    BLT.S LR3 LR11 row_loop ;;
    HALT ;;
{% else %}
{% set pack = 9 if in0_d3 <= 14 else in0_d2 %}
{% set tiles = (in0_d2 + pack - 1) // pack %}
{% set pitch = (pack * in0_d3 + 127) // 128 %}
{% set tail = ((in0_d2 - 1) % pack + 1) * in0_d3 %}
{% set active = (tiles - 1) * pitch + (tail + 127) // 128 %}
{% set padding = tiles * pitch - active %}
{% macro channel(next_channel, branch='') %}
{% for r in range(active) %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.last_tail if loop.last else (cr.full_tail if (r + 1) % pitch == 0 else cr.full)) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1
    {% if loop.first %}; INC LR5 1{% endif %}
    {% if not loop.last or next_channel %}; INC LR1 {{ 1 + (padding if loop.last else 0) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %}
    {% if loop.last and active > 1 and not next_channel %}; SET LR5 CR0 ; INC LR4 1{% endif %}
    {% if loop.last %}{{ branch }}{% endif %} ;;
{% endfor %}
{% if padding %}
    INC LR2 {{ padding }} ;;
{% endif %}
{% endmacro %}
{% macro block(tag, count, limit) %}
    SET LR5 CR0 ; LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR1 1 ;;
    DEC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if count > 1 %}
{{ tag }}_channel:
{% if padding %}
    {{ channel(true) }}
    BLT.S LR5 {{ limit }} {{ tag }}_channel ;;
{% else %}
    {{ channel(true, '; BLT.S LR5 ' ~ limit ~ ' ' ~ tag ~ '_channel') }}
{% endif %}
{% endif %}
    {{ channel(false) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; DEC LR1 1 ;;
    DEC LR2 1 ; DEC LR5 1 ;;
col_channel:
    LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ channel(false) }}
    {% if active <= 1 %}SET LR5 CR0 ; INC LR4 1 ;;{% endif %}
    DEC LR5 1 ; BLT.S LR4 LR14 col_channel ;;
    HALT ;;
{% endif %}
{#
    SET LR4 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
{% if (in0_d1 - 1) // 128 > 0 %}
scale_block:
    {{ block('full', 128, 'LR12') }}
    {% if padding %}INC LR1 {{ padding }} ; {% endif %}INC LR4 1 ; BLT.S LR4 LR14 scale_block ;;
{% endif %}
    {{ block('tail', (in0_d1 - 1) % 128 + 1, 'LR13') }}
    HALT ;;
#}
