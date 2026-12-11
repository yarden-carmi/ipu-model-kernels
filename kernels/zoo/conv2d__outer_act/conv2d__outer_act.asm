{% set full = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro adjust(reg, n) %}
{% if n %}{{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ n | abs }} ;;{% endif %}
{% endmacro %}

{# Keep both coefficient digits resident while scanning one vertical tile.
   Reduce directly into output lanes; the low digit prefetches the next pixel. #}
{% macro dot(bank) %}
    MULT.RC.VV LR0 {{ bank }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR3 {{ full }}
{%- endmacro %}
{% macro tap(tile, ky, kx, n) %}
    {% set dy = ky - padding %}
    {% set dx = kx - padding %}
    {% set first = [0, -128 * tile - dy] | max %}
    {% set end = [n, in0_d2 - 128 * tile - dy] | min %}
    {% set tag = tile ~ '_' ~ ky ~ '_' ~ kx %}
    {% if end > first %}
    {% if padding and dx == -1 %}BEQ LR2 CR0 skip_{{ tag }} ;;{% endif %}
    {% if padding and dx == 1 %}BEQ LR2 {{ cr.xlast }} skip_{{ tag }} ;;{% endif %}
    LD.MULT R0 LR7 {{ cr.weights }} ; SET LR6 LR8 ; SET LR3 CR0 ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{ cr.weights }} ; SET LR11 CR0 ; INC LR7 1 ;;
    {{ adjust('LR6', (first + dy) * in0_d3 + dx) }}
    {{ adjust('LR3', first - 1) }}
    {{ adjust('LR11', end - (3 if ky == 0 and kx < 2 else 2)) }}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    {% if end - first > 1 %}
scan_{{ tag }}:
    {% if ky == 0 and kx < 2 %}
    {{ dot('R0') }} ; INC LR3 1 ; ADD LR6 LR6 {{ cr.width }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BLT.S LR3 LR11 scan_{{ tag }} ;;
    {% else %}
    {{ dot('R0') }} ; INC LR3 1 ; ADD LR6 LR6 {{ cr.width }} ;;
    {{ dot('R1') }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BLT.S LR3 LR11 scan_{{ tag }} ;;
    {% endif %}
    {% endif %}
    {{ dot('R0') }} ; INC LR3 1 ;;
    {% if ky != 0 or kx >= 2 %}{{ dot('R1') }} ;;{% endif %}
    {% if padding and dx %}
    B next_{{ tag }} ;;
skip_{{ tag }}:
    INC LR7 2 ;;
next_{{ tag }}:
    {% endif %}
    {% else %}
    INC LR7 2 ;;
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
channel:
    SET LR2 CR0 ;;
column:
    SET LR8 LR2 ;;
{% for tile in range((out0_d2 + 127) // 128) %}
    {% set n = [128, out0_d2 - 128 * tile] | min %}
    {% if tile %}ADD LR8 LR8 {{ cr.chunkstep }} ;;{% endif %}
    SET LR7 LR9 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    {% for ky in range(kh) %}{% for kx in range(kw) %}{{ tap(tile, ky, kx, n) }}{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if n == 128 else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.osize }}.H column ;;
    INC LR9 20 ;;
    BLT.S LR9 {{ cr.wend }} channel ;;
    HALT ;;
