{# Keep the first/middle/last 5/4/5 replication and byte-pair scatter.
   Walk input heights outside channels to match the output row order. #}
{% set pack = [1, 128 // in0_d3] | max %}
{% set chunks = (in0_d3 + 127) // 128 %}

{% macro store(ds, repeats) %}
    SET LR13 LR2 ; INC LR2 1 ; SET LR3 CR0 ;;
    {% for r in range(repeats) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    {% if not loop.last %}
    ADD LR13 LR13 {{ cr.out_stride }} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}

{% macro scatter(n) %}
    SET LR10 {{ cr.dst_lo }} ; SET LR11 {{ cr.dst_hi }} ;;
    ADDB LRD10 LR3 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-n }} ; INC LR3 {{ n }} ;;
{% endmacro %}

{% macro pixel(tag, n, repeats) %}
    {% if out0_d3 > 128 %}
    SET LR14 LR3 ;;
    INC LR14 {{ n }} ;;
    DEC LR14 128 ;;
    BLT.S CR0 LR14 split_{{ tag }} ;;
    {% endif %}
    {{ scatter(n) }}
    {% if out0_d3 > 128 %}
    B check_{{ tag }} ;;
split_{{ tag }}:
    SET LR15 CR0 ;;
    INC LR15 {{ n }} ;;
lane_{{ tag }}:
    {{ scatter(1) }}
    DEC LR15 1 ;;
    SET LR14 LR3 ;;
    DEC LR14 128 ;;
    BLT.S LR14 CR0 no_flush_{{ tag }} ;;
    {{ store(cr.ds ~ '.L', repeats) }}
no_flush_{{ tag }}:
    BLT.S CR0 LR15 lane_{{ tag }} ;;
    B pixel_done_{{ tag }} ;;
check_{{ tag }}:
    BLT.S LR14 CR0 pixel_done_{{ tag }} ;;
    {{ store(cr.ds ~ '.L', repeats) }}
pixel_done_{{ tag }}:
    {% endif %}
{% endmacro %}

{% macro next_pixel(tag) %}
    ADDBI LRD8 1 ;;
    {% if chunks > 1 %}
    BLT.S CR0 LR8 source_ready_{{ tag }} ;;
    SET LR8 CR0 ; SET LR9 CR0 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
source_ready_{{ tag }}:
    {% endif %}
{% endmacro %}

{% macro input_y(tag, repeats) %}
    SET LR5 LR6 ; ADD LR7 LR6 {{ cr.channel_sweep }} ;;
channel_{{ tag }}:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if pack > 1 %}
    ADDB LRD8 LR12 ;;
    {% endif %}
    {{ pixel(tag ~ '_first', 5, repeats) }}
    {{ next_pixel(tag ~ '_first') }}
    SET LR4 {{ cr.width }} ;;
    DEC LR4 2 ;;
    BEQ LR4 CR0 last_x_{{ tag }} ;;
middle_x_{{ tag }}:
    {{ pixel(tag ~ '_middle', 4, repeats) }}
    {{ next_pixel(tag ~ '_middle') }}
    DEC LR4 1 ;;
    BLT.S CR0 LR4 middle_x_{{ tag }} ;;
last_x_{{ tag }}:
    {{ pixel(tag ~ '_last', 5, repeats) }}
    {{ store(cr.ds ~ '.H', repeats) }}
    {% if chunks > 1 %}
    DEC LR5 {{ chunks - 1 }} ;;
    {% endif %}
    ADD LR5 LR5 {{ cr.plane_rows }} ;;
    BLT.S LR5 LR7 channel_{{ tag }} ;;
    {% for r in range(repeats - 1) %}
    ADD LR2 LR2 {{ cr.out_stride }} ;;
    {% endfor %}
{% endmacro %}

{% macro next_y(tag) %}
    {% if pack > 1 %}
    INC LR12 {{ in0_d3 }} ;;
    SET LR14 LR12 ;;
    DEC LR14 {{ pack * in0_d3 }} ;;
    BLT.S LR14 CR0 slot_ready_{{ tag }} ;;
    SET LR12 CR0 ;;
    {% endif %}
    INC LR6 {{ chunks }} ;;
slot_ready_{{ tag }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
batch:
    SET LR12 CR0 ; SET LR1 {{ cr.middle_y }} ;;
    {{ input_y('top', 5) }}
    {{ next_y('top') }}
    BEQ LR1 CR0 bottom ;;
middle_y:
    {{ input_y('middle', 4) }}
    {{ next_y('middle') }}
    DEC LR1 1 ;;
    BLT.S CR0 LR1 middle_y ;;
bottom:
    {{ input_y('bottom', 5) }}
    SUB LR6 LR7 {{ cr.plane_rows }} ;;
    INC LR6 {{ chunks }} ;;
    BLT.S LR6 {{ cr.input_rows }} batch ;;
    HALT ;;
