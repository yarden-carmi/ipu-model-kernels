{# Keep the first/middle/last 5/4/5 replication and byte-pair scatter.
   Columns occupy packed slots; heights select lanes within each slot.
   Write one channel plane at a time, with contiguous horizontal rows. #}
{% set pack = [1, 128 // in0_d2] | max %}
{% set chunks = (in0_d2 + 127) // 128 %}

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
    {% if pack > 1 %}
    DEC LR7 1 ;;
    BEQ LR7 CR0 next_group_{{ tag }} ;;
    ADDBI LRD8 {{ in0_d2 }} ; B source_ready_{{ tag }} ;;
next_group_{{ tag }}:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR7 {{ pack }} ; ADDB LRD8 LR12 ;;
    {% endif %}
    INC LR5 {{ chunks }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
source_ready_{{ tag }}:
{% endmacro %}

{% macro input_y(tag, repeats) %}
    SET LR5 LR6 ; SET LR7 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if pack > 1 %}
    INC LR7 {{ pack }} ;;
    {% endif %}
    ADDB LRD8 LR12 ;;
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
    {% for r in range(repeats - 1) %}
    ADD LR2 LR2 {{ cr.out_stride }} ;;
    {% endfor %}
{% endmacro %}

{% macro next_y(tag) %}
    INC LR12 1 ;;
    {% if chunks > 1 %}
    SET LR14 LR12 ;;
    DEC LR14 128 ;;
    BLT.S LR14 CR0 slot_ready_{{ tag }} ;;
    SET LR12 CR0 ;;
    INC LR6 1 ;;
    {% endif %}
slot_ready_{{ tag }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
plane:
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
    ADD LR6 LR6 {{ cr.plane_step }} ;;
    BLT.S LR6 {{ cr.input_rows }} plane ;;
    HALT ;;
