{# Each scratch row holds a 4-token by 32-feature tile, token-major.
   Visit features in increasing source-lane order so their row addresses
   need a carry at most once per tile. #}
{% set features = [] %}
{% for f in range(32) %}
{% set _ = features.append(((f * in0_d1) % 128, f, (f * in0_d1) // 128)) %}
{% endfor %}
{% set features = features | sort %}
{% set large = [] %}
{% for i in range(1,32) %}
{% set delta = features[i][2] - features[i-1][2] %}
{% if delta > 255 or delta < -255 %}{% set _ = large.append(delta) %}{% endif %}
{% endfor %}
{% set cached = large[0] if large else 0 %}
{% macro step(reg, delta) %}
{% if delta and delta == cached %}; ADD {{ reg }} {{ reg }} LR14
{% elif delta > 0 %}; INC {{ reg }} {{ [delta,255] | min }}
{% elif delta < 0 %}; DEC {{ reg }} {{ [-delta,255] | min }} {% endif %}
{% endmacro %}
{% macro gather(i, path) %}
{% set s,f,r = features[i] %}
{% set prev = features[i-1] if i else (0,0,0) %}
{% set delta = s - prev[0] %}
{% set next_row = features[i+1][2]-r if i < 31 else 0 %}
{% set slow = next_row != cached and (next_row > 255 or next_row < -255) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 4
    {% if i == 0 and out0_d2 // 128 <= 4 %}; ADD LR10 LR10 {{ cr.quarter_stride }} ; INC LR9 1 {% endif %}
    {% if delta and path != 'entry' %}; ADDBI LRD2 {{ delta }} {% endif %}
    {% if f != prev[1] %}; ADDBI LRD4 {{ f - prev[1] }} {% endif %}
    {% if i < 31 %}
        {{ step('LR6', next_row) }} {% if not slow %}; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %}
        {% if slow %} ;;
        {% for part in range((next_row | abs - 1) // 255) %}
        {{ 'INC' if next_row > 0 else 'DEC' }} LR6 {{ [255, (next_row | abs) - 255 * (part+1)] | min }}
        {% if not loop.last %} ;; {% endif %}
        {% endfor %}
        ; LD.MULT R0 LR6 {{ cr.in0 }}
        {% endif %}
        {% if path == 'before' and features[i+1][0] != s %}
        ; BGE.S LR3 {{ cr.threshold2 if delta else cr.threshold1 }} carry_{{ i+1 }}
        {% elif path == 'entry' %}; BEQ CR0 CR0 after_{{ i+1 }} {% endif %}
    {% else %}
        ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_in0 }}.L {{ cr.tile }} LR9
        ; BLT.S LR9 LR12 tile
    {% endif %} ;;
{% endmacro %}
{% if cached %}
    SET LR14 CR0 ;;
{% for part in range(((cached | abs) + 254) // 255) %}
    {{ 'INC' if cached > 0 else 'DEC' }} LR14 {{ [255, (cached | abs) - part * 255] | min }} ;;
{% endfor %}
{% endif %}
    DEC LR11 1 ;;
quad:
{% if out0_d2 // 128 <= 4 %}
    SET LR10 LR7 ; SET LR9 CR0 ; SET LR4 {{ cr.source4 }} ;;
    DEC LR9 1 ; ADDB LRD4 LR8 ;;
    SET LR15 LR4 ;;
tile:
    SET LR3 LR15 ; SET LR5 {{ cr.dest4 }} ; SET LR6 LR10 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% else %}
    SET LR10 LR7 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
tile:
    SET LR3 {{ cr.source4 }} ; SET LR5 {{ cr.dest4 }} ; SET LR6 LR10 ;;
    ADDB LRD2 LR8 ; ADD LR10 LR10 {{ cr.quarter_stride }} ; INC LR9 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% endif %}
{% for i in range(32) %}
    {{ gather(i, 'before') }}
{% endfor %}
    BEQ CR0 CR0 output_quad ;;
advance:
{% if cached %}
    SET LR6 CR0 ;;
    INC LR6 124 ;;
{% endif %}
    BLT.S LR8 {{ 'LR6' if cached else 'LR14' }} lane_next ;;
    SET LR8 CR0 ; INC LR7 1 ; BEQ CR0 CR0 quad_next ;;
lane_next:
    INC LR8 4 ;;
quad_next:
    INC LR1 1 ; BLT.S LR1 LR13 quad ;;
    HALT ;;

{% for i in range(1,32) %}
{% set delta = features[i][0]-features[i-1][0] %}
{% if delta %}
carry_{{ i }}:
    INC LR6 1 ; ADDBI LRD2 {{ delta - 128 }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ gather(i, 'entry') }}
{% if i == 31 %}    BEQ CR0 CR0 output_quad ;;{% endif %}
{% endif %}
{% endfor %}
{% for i in range(2,32) %}
after_{{ i }}:
    {{ gather(i, 'after') }}
{% endfor %}
    BEQ CR0 CR0 output_quad ;;

{# Read four tiles per output row. The load in each tile's last reshape
   prefetches the next tile (or the second addend for the final tile). #}
{% macro output_row(t, unrolled=false, more=false) %}
{% for i in range(16) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0
    {% if not i and not unrolled %}; INC LR9 1 {% endif %}
    {% if i %}; ADDBI LRD4 8 ; ADDBI LRD2 {{ -24 if i % 4 == 0 else 8 }} {% endif %}
    {% if i % 4 == 3 %}
       {% if i == 15 %}; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in1 }} {% else %}; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tile }} {% endif %}
    {% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR6 1 ; ADDBI LRD2 -24 ; ADDBI LRD4 -120
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11
    {% if unrolled and more %}; LD.MULT R0 LR6 {{ cr.tile }}
    {% elif not unrolled %}; BGE.S LR15 LR9 output_{{ t }}{% endif %} ;;
{% endmacro %}
output_quad:
{% for t in range(4) %}
    SET LR2 {{ cr.source4 }} ; SET LR3 {{ cr.map8_hi }} ; SET LR6 CR0 ;;
    {% if t %}ADDBI LRD2 {{ t * 32 }} ;{% else %}SET LR9 CR0 ;{% endif %} SET LR4 {{ cr.source4 }} ; SET LR5 {{ cr.map8_hi }} ;;
{% if t %}    SET LR9 CR0 ;;{% endif %}
output_{{ t }}:
    LD.MULT R0 LR6 {{ cr.tile }} ;;
{% if out0_d2 // 128 <= 4 %}
{% for chunk in range(out0_d2 // 128) %}
    {{ output_row(t, true, not loop.last) }}
{% endfor %}
{% else %}
    {{ output_row(t) }}
{% endif %}
{% endfor %}
    BEQ CR0 CR0 advance ;;
