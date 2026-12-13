{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qx = cr.qf_in1 ~ '.L' %}
{% set group0 = (4 * in0_d3 + 127) // 128 %}
{% set head = in1_d2 % 128 %}
{% set short = in0_d1 <= 32 and in0_d2 % in0_d1 == 0 and 128 % in0_d3 == 0 %}
{% macro set_size(reg, size) %}
    SET {{ reg }} CR0 ;;
{% if size >= 256 %}
    INC {{ reg }} {{ 128 if size == 65536 else size // 256 }} ;;
{% for bit in range(9 if size == 65536 else 8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if size % 256 %}
    INC {{ reg }} {{ size % 256 }} ;;
{% endif %}
{% endmacro %}
{% macro plane_pixels(reg) %}
{% if in0_d2 < 32768 %}
    SET {{ reg }} {{ cr.pixels }}.L ;;
{% else %}
    {{ set_size(reg, in0_d2) }}
{% endif %}
{% endmacro %}
{% macro store(ds, extra='') %}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {{ extra }} ;;
{% endmacro %}
{% macro load_weight() -%}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0
{%- endmacro %}
{% macro mac(src, first=false) -%}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load_weight() }}
{%- endmacro %}
{% macro prefix(first) -%}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qx }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro lanes(tag) %}
    LD.MULT R0 LR14 {{ cr.in0 }} ; DEC LR1 1 ; DEC LR15 2 ;;
{{ tag }}:
    {{ mac('LR1') }} ; INC LR1 1 ; BLT.S LR1 LR15 {{ tag }} ;;
{% endmacro %}
{% macro slot_row() %}
    SET LR14 LR2 ; SET LR1 LR11 ;;
{% if group0 > 1 %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
{% for r in range(1, group0) %}
    BLT.S LR1 LR15 slot_ready ;;
    DEC LR1 128 ; INC LR14 1 ;;
{% endfor %}
{% endif %}
slot_ready:
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
batch:
    {{ plane_pixels('LR9') }}
{% if in1_d1 < 32768 %}
    SET LR10 {{ cr.pixels }}.H ; SET LR12 CR0 ;;
{% else %}
    {{ set_size('LR10', in1_d1) }}
    SET LR12 CR0 ;;
{% endif %}
pixel:
{% if in1_d2 >= 128 %}
    SET LR6 {{ cr.counts }}.H ;;
prefix_row:
    LD.MULT R0 LR13 {{ cr.in1 }} ; INC LR13 1 ;;
    {{ prefix(true) }} ;;
    {{ store(f, '; DEC LR6 1 ; BNE LR6 CR1 prefix_row') }}
{% endif %}
{% if short %}
    SET LR2 LR8 ; SET LR11 LR12 ;;
    {{ slot_row() }}
    SET LR2 LR14 ; SET LR3 LR1 ; SET LR15 LR1 ;;
    DEC LR3 1 ; INC LR15 {{ in0_d3 }} ;;
    DEC LR15 2 ;;
{% endif %}
    SET LR4 CR0 ; SET LR6 {{ cr.counts }}.L ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
tile:
{% if short %}
    {{ mac('CR1', true) }} ; SET LR14 LR2 ;;
{% else %}
    {{ mac('CR1', true) }} ; SET LR2 LR8 ; SET LR3 LR9 ;;
{% endif %}
{% if head %}
    SET LR1 {{ cr.counts }}.L ;;
    BNE LR6 LR1 no_head ;;
    LD.MULT R0 LR13 {{ cr.in1 }} ; INC LR13 1 ;;
    {{ prefix(false) }} ;;
no_head:
{% endif %}
{% if short %}
{% for i in range(in0_d1) %}
    SET LR1 LR3{% if i %} ; ADD LR14 LR14 {{ cr.pixel_stride }}{% endif %} ; LD.MULT R0 LR14 {{ cr.in0 }} ;;
short_lane_{{ i }}:
    {{ mac('LR1') }} ; INC LR1 1 ; BLT.S LR1 LR15 short_lane_{{ i }} ;;
{% endfor %}
{% else %}
    SET LR11 LR12 ;;
    {{ set_size('LR7', in0_d1) }}
{# The merge follows flat storage order: pixel first, then plane. The
   physical group interleaves four planes at each pixel instead. #}
chunk:
    {{ slot_row() }}
    SET LR15 LR1 ;;
    INC LR15 {{ in0_d3 }} ;;
{% if 128 % in0_d3 != 0 %}
    SET LR1 LR15 ;;
    DEC LR1 129 ;;
    BGE.S LR1 CR0 split_chunk ;;
    SET LR1 LR15 ;;
    DEC LR1 {{ in0_d3 }} ;;
{% endif %}
    {{ lanes('lane') }}
{% if 128 % in0_d3 != 0 %}
    B advance ;;
split_chunk:
    SET LR1 LR15 ;;
    DEC LR1 {{ in0_d3 }} ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    {{ lanes('split_low') }}
    SET LR1 LR11 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
{% for r in range(1, group0) %}
    BLT.S LR1 LR15 split_offset_ready ;;
    DEC LR1 128 ;;
{% endfor %}
split_offset_ready:
    INC LR14 1 ; SET LR15 LR1 ; SET LR1 CR0 ;;
    DEC LR15 {{ 128 - in0_d3 }} ;;
    {{ lanes('split_high') }}
{% endif %}
advance:
    ADD LR2 LR2 {{ cr.pixel_stride }} ; DEC LR3 1 ; BNE LR3 CR1 chunk_check ;;
    SUB LR2 LR2 {{ cr.batch_rows }} ; INC LR11 {{ in0_d3 }} ;;
    {{ plane_pixels('LR3') }}
    BNE LR11 {{ cr.full }}.H chunk_check ;;
    SET LR11 CR0 ; INC LR2 {{ group0 }} ;;
chunk_check:
    DEC LR7 1 ; BNE LR7 CR1 chunk ;;
{% endif %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(f, '; B tile') }}
last_tile:
{% if short %}
    ADD LR8 LR8 {{ cr.tail }}.H ; DEC LR9 {{ in0_d1 }} ;;
    BNE LR9 CR0 save_done ;;
    SUB LR8 LR8 {{ cr.batch_rows }} ; INC LR12 {{ in0_d3 }} ;;
    {{ plane_pixels('LR9') }}
    BNE LR12 {{ cr.full }}.H save_done ;;
    SET LR12 CR0 ; INC LR8 {{ group0 }} ;;
save_done:
{% else %}
    SET LR8 LR2 ; SET LR9 LR3 ; SET LR12 LR11 ;;
{% endif %}
    {{ store(cr.tail ~ '.L', '; DEC LR10 1 ; BNE LR10 CR1 pixel') }}
    ADD LR8 LR8 {{ cr.batch_rows }} ;;
{% set groups_end = (in0_d1 // 4) * group0 %}
{% if groups_end > 255 %}
    {{ set_size('LR14', groups_end) }}
    SUB LR8 LR8 LR14 ;;
{% elif groups_end %}
    DEC LR8 {{ groups_end }} ;;
{% endif %}
    BLT.S LR13 {{ cr.last_prefix_row }} batch ;;
    HALT ;;
