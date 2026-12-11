{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set seg = (in0_d2 + 127) // 128 %}
{% set fast = k == 2 and padding == 0 and seg == 1 %}

{% macro reduce(src, first) %}
    MULT.EE {{ src }} CR1 0 LR9 {{ cr.one }}.L {{ q }} ; AGG.MAX{{ '.FIRST' if first else '' }} LR4 {{ cr.one }}.L
{%- endmacro %}

{# Keep the starter's per-pixel running max. A column is now a row
   in XMEM, and the vertical tap selects a lane within that column. #}
{% macro tap(kx, id) %}
    SET LR6 LR2 ; SET LR5 LR3 ; SET LR15 LR3 ;;
    INC LR15 {{ k - 1 }} {% if kx %}; INC LR6 {{ kx }}{% endif %} ;;
    {% if padding %}
    BLT.S LR6 CR0 skip_{{ id }} ;;
    BGE.S LR6 {{ cr.w }} skip_{{ id }} ;;
    BGE.S LR5 CR0 valid_{{ id }} ;;
    SET LR5 CR0 ;;
valid_{{ id }}:
    {% endif %}
    SET LR7 LR0 ;;
    {% for s in range(seg) %}ADD LR7 LR7 LR6 ;;{% endfor %}
    {% if seg == 1 %}LD.MULT R0 LR7 {{ cr.in0 }} ;;{% endif %}
vertical_{{ id }}:
    BGE.S LR5 {{ cr.h }} skip_{{ id }} ;;
    BLT.S LR15 LR5 skip_{{ id }} ;;
    {% if seg > 1 %}
    SET LR6 LR5 ; SET LR7 LR0 ;;
    {% for step in range(0, kx * seg, 255) %}INC LR7 {{ [255, kx * seg - step] | min }} ;;{% endfor %}
    {% for s in range(seg) %}ADD LR7 LR7 LR2 ;;{% endfor %}
chunk_{{ id }}:
    DEC LR6 128 ;;
    BLT.S LR6 CR0 load_{{ id }} ;;
    INC LR7 1 ; BEQ CR0 CR0 chunk_{{ id }} ;;
load_{{ id }}:
    INC LR6 128 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {% endif %}
    {% set src = 'LR5' if seg == 1 else 'LR6' %}
    BNE LR8 CR0 max_{{ id }} ;;
    {{ reduce(src, true) }} ; INC LR8 1 ; BEQ CR0 CR0 advance_{{ id }} ;;
max_{{ id }}:
    {{ reduce(src, false) }} ;;
advance_{{ id }}:
    INC LR5 1 ; BLT.S LR5 LR15 vertical_{{ id }} ;;
skip_{{ id }}:
{% endmacro %}

{# Use the first and last tap words to load the next column into the
   other bank. The final pixel deliberately does not prefetch. #}
{% macro pair(prefetch, back='') %}
    {{ reduce('LR3', true) }} ; INC LR4 1 ; INC LR7 1 ; LD.MULT R1 LR7 {{ cr.in0 }} ;;
    {{ reduce('LR5', false) }} ;;
    {{ reduce('LR6', false) }} ;;
    {{ reduce('LR15', false) }} {% if prefetch %}{% if stride > 1 %}; INC LR7 {{ stride - 1 }}{% endif %} ; LD.MULT R0 LR7 {{ cr.in0 }}{% endif %}{% if back %} ; INC LR14 1 ; BLT.S LR14 CR0 {{ back }}{% endif %} ;;
{% endmacro %}

{% macro cyclic_pair(prefetch, back='') %}
    MULT.RC.VE LR3 CR1 0 LR9 {{ cr.one }}.H {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.H ; INC LR4 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR6 CR1 0 LR9 {{ cr.one }}.H {{ q }} ; AGG.MAX LR4 {{ cr.one }}.H {% if prefetch %}; INC LR7 {{ stride - 1 }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9{% endif %}{% if back %} ; INC LR14 1 ; BLT.S LR14 CR0 {{ back }}{% endif %} ;;
{% endmacro %}

{% macro block(id, count, ds) %}
    SET LR4 CR0 ; SET LR14 CR0 ;;
    {% if fast %}
    {% if stride == 2 %}
    SET LR5 CR0 ;; INC LR5 2 ;; BLT.S LR8 LR5 cyclic_{{ id }} ;;
    INC LR5 5 ;; BGE.S LR8 LR5 cyclic_{{ id }} ;;
    ADD LR5 LR3 CR1 ;;
    {% endif %}
    DEC LR4 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {% if count <= 32 %}
        {% for x in range(count) %}{{ pair(not loop.last) }}{% endfor %}
    {% else %}
        DEC LR14 {{ count - 2 }} ;;
pixel_{{ id }}:
        {{ pair(true, 'pixel_' ~ id) }}
        {{ pair(false) }}
    {% endif %}
    {% if stride == 2 %}
    B finish_{{ id }} ;;
cyclic_{{ id }}:
    DEC LR4 1 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ;;
    INC LR15 128 ;;
    {% if count <= 32 %}
        {% for x in range(count) %}{{ cyclic_pair(not loop.last) }}{% endfor %}
    {% else %}
        DEC LR14 {{ count - 2 }} ;;
cyclic_pixel_{{ id }}:
        {{ cyclic_pair(true, 'cyclic_pixel_' ~ id) }}
        {{ cyclic_pair(false) }}
    {% endif %}
finish_{{ id }}:
    {% endif %}
    {% else %}
    {% if count > 1 %}DEC LR14 {{ count - 1 }} ;;{% endif %}
pixel_{{ id }}:
    SET LR8 CR0 ;;
    {% for kx in range(k) %}{{ tap(kx, id ~ '_' ~ kx) }}{% endfor %}
    INC LR2 {{ stride }} ;;
    INC LR4 1 ; INC LR14 1 ; BLT.S LR14 CR0 pixel_{{ id }} ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    SET LR1 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    SET LR9 CR0 ;;
channel:
    SET LR0 LR12 ; SET LR11 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR13 CR0 ;;
    {% if fast and stride == 2 %}SET LR8 CR0 ;;{% endif %}
    {% if padding %}DEC LR3 {{ padding }} ;;{% endif %}
row:
    {% if fast %}
    SET LR7 LR0 ; ADD LR5 LR3 CR1 ; SET LR6 LR3 ;;
    INC LR6 128 ;;
    ADD LR15 LR6 CR1 ;;
    {% else %}
    SET LR2 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
    {% endif %}
    {% for b in range((out0_d3 + 127) // 128) %}
        {% set count = [128, out0_d3 - b * 128] | min %}
        {{ block(b, count, cr.full if count == 128 else cr.tail) }}
        {% if fast and stride > 1 and not loop.last %}INC LR7 {{ stride - 1 }} ;;{% endif %}
    {% endfor %}
    INC LR3 {{ stride }} ; INC LR13 1 ; {% if fast and stride == 2 %}INC.MODP2 LR8 CR1 3 ; {% endif %}BLT.S LR13 {{ cr.last_y }} row ;;
    ADD LR0 LR0 {{ cr.batch_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.last_batch }} batch ;;
    ADD LR12 LR12 {{ cr.input_plane }} ; INC LR10 1 ; BLT.S LR10 {{ cr.last_channel }} channel ;;
    HALT ;;
