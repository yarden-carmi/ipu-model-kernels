{# Keep the first/middle/last 5/4/5 replication in both axes. Walk
   columns outside rows so each group of eight columns streams into R_ACC. #}
{% macro clear(advance=false) %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 CR0 {% if advance %}; INC LR2 1 {% endif %};;
{% endmacro %}

{% macro store(ds='CR15.L') %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {{ clear(true) }}
{% endmacro %}

{% macro scatter(n) %}
    SET LR10 {{ cr.dst_lo }} ; SET LR11 {{ cr.dst_hi }} ;;
    ADDB LRD10 LR3 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-n }} ; INC LR3 {{ n }} ;;
{% endmacro %}

{% macro pixel(tag, n) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    ADD LR6 LR6 {{ cr.width }} ; SET LR14 LR3 ;;
    INC LR14 {{ n }} ;;
    BLT.S {{ cr.row_lanes }} LR14 split_{{ tag }} ;;
    {{ scatter(n) }}
    BLT.S LR3 {{ cr.row_lanes }} pixel_done_{{ tag }} ;;
    {{ store() }}
    B pixel_done_{{ tag }} ;;
split_{{ tag }}:
    SET LR14 CR0 ;;
    INC LR14 {{ n }} ;;
lane_{{ tag }}:
    {{ scatter(1) }}
    BLT.S LR3 {{ cr.row_lanes }} no_flush_{{ tag }} ;;
    {{ store() }}
no_flush_{{ tag }}:
    DEC LR14 1 ;;
    BLT.S CR0 LR14 lane_{{ tag }} ;;
pixel_done_{{ tag }}:
{% endmacro %}

{% macro finish_group(tag) %}
    BEQ LR3 CR0 padding_{{ tag }} ;;
    {{ store('CR14.H' if tag == 'tail' else 'CR14.L') }}
padding_{{ tag }}:
    BEQ LR2 LR13 group_done_{{ tag }} ;;
pad_{{ tag }}:
    {{ store('CR15.H') }}
    BLT.S LR2 LR13 pad_{{ tag }} ;;
group_done_{{ tag }}:
    ADD LR13 LR13 {{ cr.group_rows }} ; SET LR12 CR0 ;;
    INC LR12 8 ;;
{% endmacro %}

{% macro columns(tag, count) %}
    SET LR5 CR0 ;;
    INC LR5 {{ count }} ;;
column_{{ tag }}:
    SET LR6 LR15 ; SET LR7 {{ cr.middle_y }} ;;
    {{ pixel(tag ~ '_top', 5) }}
    BEQ LR7 CR0 bottom_{{ tag }} ;;
vertical_{{ tag }}:
    {{ pixel(tag ~ '_middle', 4) }}
    DEC LR7 1 ;;
    BLT.S CR0 LR7 vertical_{{ tag }} ;;
bottom_{{ tag }}:
    {{ pixel(tag ~ '_bottom', 5) }}
    DEC LR12 1 ;;
    BLT.S CR0 LR12 next_column_{{ tag }} ;;
    {{ finish_group(tag) }}
next_column_{{ tag }}:
    DEC LR5 1 ;;
    BLT.S CR0 LR5 column_{{ tag }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR13 {{ cr.group_rows }} ;;
    {{ clear() }}
channel:
    SET LR15 CR0 ;;
batch:
    SET LR4 {{ cr.width }} ; SET LR12 CR0 ;;
    DEC LR4 2 ; INC LR12 8 ;;
    {{ columns('first', 5) }}
    INC LR15 1 ;;
    BEQ LR4 CR0 last_x ;;
middle_x:
    {{ columns('middle', 4) }}
    INC LR15 1 ; DEC LR4 1 ;;
    BLT.S CR0 LR4 middle_x ;;
last_x:
    {{ columns('last', 5) }}
    {# 4*w+2 is never a multiple of eight; flush its final group. #}
    {{ finish_group('tail') }}
    ADD LR15 LR15 {{ cr.batch_step }} ;;
    BLT.S LR15 {{ cr.input_rows }} batch ;;
    DEC LR1 1 ; ADDBI LRD8 1 ;;
    BLT.S CR0 LR1 channel ;;
    HALT ;;
