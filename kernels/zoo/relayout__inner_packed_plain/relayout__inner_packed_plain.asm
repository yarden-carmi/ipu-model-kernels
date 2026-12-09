{# Each tile covers 18 height positions, aligned to both packing factors. #}
{% macro tile(n, tag) %}
{% set w = in0_d3 %}
{% set run = ((w * 9 + 511) // 512) * 512 %}
{% for pair in range((n + 1) // 2) %}
{% set count = [2, n - pair * 2]|min %}
{% for outrow in range((w * 2 + 127) // 128) %}
{% for slot in range(count) %}
{% set h = pair * 2 + slot %}
{% set src = (h // 9) * run + (h % 9) * w %}
{% set lo = [slot * w, outrow * 128]|max %}
{% set hi = [(slot + 1) * w, (outrow + 1) * 128]|min %}
{% if hi > lo %}
{% set a = src + lo - slot * w %}
{% set b = src + hi - slot * w %}
{% for sr in range(a // 128, (b + 127) // 128) %}
{% set x = [a, sr * 128]|max %}
{% set y = [b, (sr + 1) * 128]|min %}
{% set dest = lo - outrow * 128 + x - a %}
    SET LR3 LR2 ; SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ;;
    SET LR6 {{ cr.idxlo }} ; SET LR7 {{ cr.idxhi }} ;;
    {% if sr %}INC LR3 {{ sr }} ;;{% endif %}
    {% if x % 128 %}ADDBI LRD4 {{ x % 128 }} ;;{% endif %}
    {% if dest %}ADDBI LRD6 {{ dest }} ;;{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% for k in range((y - x + 7) // 8) %}
    {% set cnt = [8, y - x - k * 8]|min %}
    {% if k == 0 and cnt < 8 %}ADDBI LRD4 {{ cnt - 8 }} ; ADDBI LRD6 {{ cnt - 8 }} ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8 - cnt }} {% if k %}; ADDBI LRD4 {{ cnt }} ; ADDBI LRD6 {{ cnt }}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.pair_tail if count == 2 and outrow == (w * 2 - 1) // 128 else cr.single_tail if count == 1 and outrow == (w - 1) // 128 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR1 1 ;;
plane:
    SET LR2 LR11 ;;
{% if in0_d2 >= 18 %}
    SET LR12 CR0 ;;
tile_loop:
    {{ tile(18, 'full') }}
    ADD LR2 LR2 {{ cr.tile_step }} ; INC LR12 1 ; BLT.S LR12 {{ cr.tile_limit }} tile_loop ;;
{% endif %}
{% if in0_d2 % 18 %}
    {{ tile(in0_d2 % 18, 'tail') }}
{% endif %}
    ADD LR11 LR11 {{ cr.plane_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.plane_limit }} plane ;;
    HALT ;;
