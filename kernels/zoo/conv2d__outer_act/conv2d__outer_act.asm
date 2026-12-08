{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set parts = (in0_d2 + 127) // 128 %}
{% set tiles = ((out0_d2 - 1) * stride) // 128 + 1 %}
{% set tile_rows = kh * parts * in0_d1 %}
{% set n = tile_rows * (tiles if stride == 2 else 1) %}
{% set fine = in0_d1 >= 128 and stride == 1 %}
{% set stream = in0_d2 > 128 and stride == 2 %}
{% macro seti(r, v) %}
    SET {{ r }} CR0 ;;
{% for i in range(0, v | abs, 255) %}
    {{ 'INC' if v > 0 else 'DEC' }} {{ r }} {{ [255, (v | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}

{# Gather each vertical tap once per input column, before visiting output
   channels. Keep the primary and cross-tile pieces on separate row scales. #}
{% macro gather(t, y, p) %}
{% set tag = t ~ '_' ~ y ~ '_' ~ p %}
{% set dy = y - padding %}
{% set source = t + (0 if p == 0 else (-1 if dy < 0 else 1)) %}
{% set active = source >= 0 and source < parts and (p == 0 or dy != 0) %}
    SET LR3 LR1 ; SET LR10 CR0 ; LD.MULT R0 LR4 {{ cr.weights }} ;;
{% if parts > 1 %}    ADD LR3 LR3 LR1 ;;{% endif %}
{% if active and source %}    INC LR3 {{ source }} ;;{% endif %}
    {{ seti('LR6', dy) }}
    {{ seti('LR7', 0 if p == 0 else (128 if dy >= 0 else 384)) }}
{% if stride == 2 %}    {{ seti('LR8', 2 * t) }}{% endif %}
{% if active %}    SUB LR3 LR3 {{ 'LR5' if stream else 'LR14' }} ;;{% endif %}
gather_{{ tag }}:
{% if active %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR7 ; ADD LR3 LR3 {{ 'LR5' if stream else 'LR14' }} ;;
{% endif %}
{% if stride == 2 %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% endif %}
{% if active %}
    MULT.RC.VV LR6 R0 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if stride == 1 else 'ACC.STRIDE 64 on off LR8' }} ;;
{% elif stride == 1 %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 LR9 gather_{{ tag }} ;;
    INC LR4 1 ;;
{% endmacro %}

{% macro mac(tag, count) %}
{% if fine %}    SET LR11 LR6 ;;{% endif %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; DEC LR7 1 ; INC LR8 127 ;;
    LD.MULT.CYCLIC LR6 {{ cr.staged }} LR0 ; INC LR5 1 ;;
{% if count > 1 %}
    {{ seti('LR12', count + 125) }}
mac_{{ tag }}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.staged }} LR0 ; BLT.S LR8 LR12 mac_{{ tag }} ;;
{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; INC LR6 1 ;;
{% if fine %}
    LD.MULT R0 LR5 {{ cr.weights }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.staged }} LR0 ; INC LR5 1 ;;
    {{ seti('LR7', -1) }}
    {{ seti('LR8', count - 3) }}
{% if count > 1 %}
fine_{{ tag }}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.staged }} LR0 ; BLT.S LR7 LR8 fine_{{ tag }} ;;
{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
{% endif %}
{% endmacro %}

{% macro compute(t) %}
    SET LR5 LR9 ; SET LR3 LR2 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR8 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R1 LR5 {{ cr.weights }} ;;
    MULT.VE LR8 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 128 ; INC LR5 1 ;;
    SET LR13 LR4 ;;
{% if t %}    ADD LR13 LR13 LR14 ;;{% endif %}
xtap_{{ t }}:
    BLT.S LR3 CR0 skip_{{ t }} ;;
    BGE.S LR3 {{ cr.in0_d3 }} skip_{{ t }} ;;
    SET LR6 LR13 ;;
{% if n // 128 %}
    {{ seti('LR10', (n // 128) - 1) }}
panel_{{ t }}:
    {{ mac(t ~ '_full', 128) }}
    DEC LR10 1 ; BGT.S LR10 CR0 panel_{{ t }} ;;
{% endif %}
{% if n % 128 %}{{ mac(t ~ '_tail', n % 128) }}{% endif %}
    B next_{{ t }} ;;
skip_{{ t }}:
    ADD LR5 LR5 {{ cr.skip_weights }} ;;
next_{{ t }}:
    INC LR3 1 ; ADD LR13 LR13 {{ cr.stage_x }} ;;
    BLT.S LR3 LR15 xtap_{{ t }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if stride == 2 else cr.tile_ds ~ ('.L' if t == 0 else '.H') }} {{ qo }} {{ cr.out0 }} LR1 {% if not stream %}; INC LR1 1{% endif %} ;;
{% endmacro %}

{% macro gather_column() %}
    SET LR4 CR0 ;;
{% for t in range(tiles) %}
{% for y in range(kh) %}
{% for p in range(parts) %}{{ gather(t, y, p) }}{% endfor %}
{% endfor %}
{% endfor %}
{% endmacro %}

{% if stream %}
    SET LR0 CR0 ; SET LR14 CR0 ;;
stream_column:
    ADD LR15 LR14 LR14 ;;
{% if padding %}    DEC LR15 {{ padding }} ;;{% endif %}
    SET LR1 LR15 ; SET LR11 LR15 ;;
    INC LR11 {{ kw }} ;;
    {{ seti('LR2', -1) }}
    {{ seti('LR5', in0_d3 * parts) }}
    {{ seti('LR9', in0_d1 - 1) }}
stream_gather:
    BLT.S LR1 CR0 stream_skip ;;
    BGE.S LR1 {{ cr.in0_d3 }} stream_skip ;;
    {{ gather_column() }}
    B stream_next ;;
stream_skip:
    ADD LR2 LR2 {{ cr.stage_x }} ;;
stream_next:
    INC LR1 1 ;;
    BLT.S LR1 LR11 stream_gather ;;
    SET LR2 LR15 ; SET LR15 LR11 ; SET LR1 LR14 ;;
    SET LR4 CR0 ;;
    {{ seti('LR9', tiles * kh * parts) }}
stream_channel:
    {{ compute(0) }}
    SET LR9 LR5 ; ADD LR1 LR1 {{ cr.out0_d3 }} ; BLT.S LR5 {{ cr.weight_end }} stream_channel ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.out0_d3 }} stream_column ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    {{ seti('LR2', -1) }}
    {{ seti('LR9', in0_d1 - 1) }}
gather_x:
    {{ gather_column() }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.in0_d3 }} gather_x ;;

    {{ seti('LR1', -1) }}
    {{ seti('LR9', tiles * kh * parts) }}
{% if stride == 1 and tiles > 1 %}    {{ seti('LR14', tile_rows) }}{% endif %}
output_channel:
    {{ seti('LR2', -padding) }}
    SET LR4 CR0 ; SET LR10 CR0 ;;
{% for p in range(padding) %}    SUB LR4 LR4 {{ cr.stage_x }} ;;{% endfor %}
column:
    SET LR15 LR2 ;;
    INC LR15 {{ kw }} ;;
{% for t in range(tiles if stride == 1 else 1) %}{{ compute(t) }}{% endfor %}
    INC LR2 {{ stride }} ;;
{% for s in range(stride) %}    ADD LR4 LR4 {{ cr.stage_x }} ;;{% endfor %}
    {{ seti('LR10', out0_d3 * stride - padding) }}
    BLT.S LR2 LR10 column ;;
    SET LR9 LR5 ; BLT.S LR5 {{ cr.weight_end }} output_channel ;;
    HALT ;;
{% endif %}
