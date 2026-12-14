{% set c = in0_d1 %}
{% set short = 128 // c if c % 16 == 0 and 128 % c == 0 and (in0_d2 * c) % 128 == 0 else 1 %}
{% set wide = c > 128 and c - 128 <= 16 and c % 16 == 0 and in0_d2 % 7 == 0 %}
{% set pack = 7 if wide else short %}
{% set rows = (c * pack + 127) // 128 %}
{% set groups = in0_d3 * ((in0_d2 + pack - 1) // pack) %}
{% set act = act_out0 | default('identity') %}

{% macro reshape(offset, first, src_step, dst_step, final) %}
    MULT.RC.VE {{ offset }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 0{% if not first %} ; ADDBI LRD8 {{ src_step }} ; ADDBI LRD10 {{ dst_step }}{% endif %}{% if final %} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.scales }} LR0{% endif %} ;;
{% endmacro %}
{% macro tile(last) %}
{% for i in range(rows) %}
{% set idx = (128 * i) % c if wide else 128 * i %}
{% set prev = (128 * ((i - 1) % rows)) % c if wide else 128 * ((i - 1) % rows) %}
{% set ds = cr.tail if i == rows - 1 else cr.full %}
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% if not (last and i == rows - 1) %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}{% if idx > prev %} ; INC LR5 {{ idx - prev }}{% elif idx < prev %} ; DEC LR5 {{ prev - idx }}{% endif %}{% if not last and i == rows - 1 %} ; BLT.S LR2 {{ cr.last_group }} stream{% endif %} ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR1 1 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
{% if wide or short > 1 %}
    SET LR8 {{ cr.map_lo }} ; SET LR9 {{ cr.map_hi }} ; SET LR10 {{ cr.map_lo }} ;;
    SET LR11 {{ cr.map_hi }} ;;
{% endif %}
{% if wide %}
{# Join the short channel tail to the head once; all product windows then read across the join. #}
    INC LR6 128 ; SET LR7 CR1 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR6 ;;
    SET LR4 LR6 ;;
    INC LR4 128 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR4 ;;
    DEC LR4 {{ c - 128 }} ; MULT.RC.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{% for i in range((c - 128) // 8) %}
    {{ reshape('LR6', i == 0, 8, 8, i == (c - 128) // 8 - 1) }}
{% endfor %}
    LD.MULT.CYCLIC LR0 {{ cr.scales }} LR6 ; INC LR5 {{ (128 * (rows - 1)) % c }} ;;
{% elif short > 1 %}
{# Repeat the packed channel vector once, not at each spatial group. #}
    LD.MULT R1 LR0 {{ cr.in1 }} ;;
{% for i in range(16) %}
    {{ reshape('LR0', i == 0, 8 - c if (8 * i) % c == 0 else 8, 8, false) }}
{% endfor %}
{# A padded zero also decodes to the scale-zero floor on an all-zero row.
   Remove it before re-encoding so the store does not round that floor twice. #}
    INC LR7 {{ 128 + c }} ; MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.scales }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scales }} LR0 ;;
{% elif rows == 2 %}
    INC LR5 128 ; SET LR7 CR1 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR5 ;;
{% endif %}

{% if groups > 1 %}
stream:
    {{ tile(false) }}
{% endif %}
    {{ tile(true) }}
    HALT ;;
