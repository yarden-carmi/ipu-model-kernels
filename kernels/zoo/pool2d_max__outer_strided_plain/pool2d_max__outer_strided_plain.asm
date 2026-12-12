{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set slab_rows = (in0_d2 * in0_d3 + 127) // 128 %}
{% set width_rows = w // 128 %}
{% set width_lanes = w % 128 %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if not loop.first %}{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}{% endif %}
{% if (value // (2 ** shift)) % 128 %}    INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;;
{% endif %}{% endfor %}
{% endmacro %}

{# The merge-view cursor skips the physical tail of each stored slab. #}
{% macro step(row, lane, pos, tag) %}
    INC.MODP2 {{ lane }} CR1 7 ; INC {{ pos }} 1 ;;
    BEQ {{ pos }} {{ cr.slab }} slab_{{ tag }} ;;
    BNE {{ lane }} CR0 stepped_{{ tag }} ;;
    B row_{{ tag }} ;;
slab_{{ tag }}:
    SET {{ pos }} CR0 ; SET {{ lane }} CR0 ;;
row_{{ tag }}:
    INC {{ row }} 1 ; LD.MULT R0 {{ row }} {{ cr.in0 }} ;;
stepped_{{ tag }}:
{% endmacro %}

{% macro normalize(tag, exit) %}
normalize_{{ tag }}:
    BLT.S LR13 {{ cr.slab }} {{ exit }} ;;
    SUB LR13 LR13 {{ cr.slab }} ; ADD LR12 LR12 LR14 ; B normalize_{{ tag }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR15 CR0 ;;
plane:
    SET LR7 CR0 ;;
{% if padding %}    DEC LR7 {{ padding }} ;;{% endif %}
column:
    SET LR12 LR1 ; SET LR13 LR2 ; SET LR11 CR0 ;;
    SET LR10 LR7 ; BGE.S LR7 CR0 clip_right ;;
    SET LR10 CR0 ;;
clip_right:
    SET LR8 LR7 ;;
    INC LR8 {{ k }} ;;
    BLT.S LR8 {{ cr.width }} horizontal_start ;;
    SET LR8 {{ cr.width }} ;;
horizontal_start:
    ADD LR13 LR13 LR10 ; SUB LR8 LR8 LR10 ;;
    B normalize_row ;;
locate_horizontal:
    B horizontal_row ;;
horizontal_row:
    SET LR6 LR13 ; SET LR5 LR12 ; SET LR10 CR0 ;;
horizontal_tap:
    BLT.S LR6 {{ cr.slab }} tap_normal ;;
    SUB LR6 LR6 {{ cr.slab }} ; INC LR5 1 ;;
tap_normal:
{% if in0_d1 <= 128 and in0_d0 == 1 %}
    SET LR3 LR5 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% else %}
    SET LR3 LR5 ; SET LR9 CR0 ;;
{% set segments = (in0_d1 + 127) // 128 %}
{% set plane_rows = in0_d2 * in0_d3 * segments %}
{# Map the merged slab index to its stored outer index and lane. #}
{% if in0_d0 > 1 %}
    {{ num('LR4', in0_d1) }}
tap_outer:
    BLT.S LR3 LR4 tap_outer_done ;;
    SUB LR3 LR3 LR4 ;;
    {{ num('LR4', plane_rows) }}
    ADD LR9 LR9 LR4 ;;
    {{ num('LR4', in0_d1) }}
    B tap_outer ;;
tap_outer_done:
{% endif %}
tap_chunk:
    BLT.S LR3 {{ cr.lanes }}.L tap_chunk_done ;;
    DEC LR3 128 ; INC LR9 1 ; B tap_chunk ;;
tap_chunk_done:
{% if segments <= 32 %}
{% for _ in range(segments) %}    ADD LR9 LR9 LR6 ;;
{% endfor %}
{% else %}
    {{ num('LR4', segments) }}
tap_multiply:
    ADD LR9 LR9 LR6 ; DEC LR4 1 ;;
    BNE LR4 CR0 tap_multiply ;;
{% endif %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% endif %}
    BNE LR10 CR0 tap_next ;;
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ one }} ; INC LR6 1 ; INC LR10 1 ; B tap_end ;;
tap_next:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ one }} ; INC LR6 1 ; INC LR10 1 ;;
tap_end:
    BLT.S LR10 LR8 horizontal_tap ;;
horizontal_store:
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.pooled }} LR11 ; ADD LR13 LR13 {{ cr.width }} ;;
    INC LR11 1 ;;
    BGE.S LR11 {{ cr.height }} horizontal_finish ;;
    BGE.S LR13 {{ cr.slab }} wrap_horizontal ;;
    B horizontal_row ;;
wrap_horizontal:
    B normalize_row ;;
    {{ normalize('row', 'locate_horizontal') }}
horizontal_finish:
    BNE LR7 {{ cr.xend }} vertical_setup ;;
    BLT.S LR7 CR0 normalize_plane ;;
    SUB LR13 LR13 LR7 ;;
    {{ normalize('plane', 'save_plane') }}
save_plane:
    SET LR1 LR12 ; SET LR2 LR13 ;;

{# Keep independent scales for horizontal maxima, then reduce directly into
   the consumer's Y lanes. The same column scratch is reused for every X. #}
vertical_setup:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR12 {{ cr.height }} ;;
    DEC LR12 {{ k - 1 }} ;;
{% if padding %}    DEC LR5 {{ padding }} ;;{% endif %}
vertical_y:
    BLT.S LR5 CR0 vertical_edge ;;
    BGE.S LR5 LR12 vertical_edge ; SET LR9 LR5 ;;
    LD.MULT R0 LR9 {{ cr.pooled }} ;;
{% macro vertical_tap(first, last) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR6 {{ one }}{% if not last %} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.pooled }}{% else %} ; B vertical_store{% endif %} ;;
{% endmacro %}
{% for tap in range(k) %}
    {{ vertical_tap(loop.first, loop.last) }}
{% endfor %}
vertical_edge:
    SET LR9 LR5 ; SET LR8 LR5 ;;
    INC LR8 {{ k }} ;;
    BLT.S LR8 {{ cr.height }} vertical_clip_top ;;
    SET LR8 {{ cr.height }} ;;
vertical_clip_top:
    BGE.S LR9 CR0 vertical_first_load ;;
    SET LR9 CR0 ;;
vertical_first_load:
    LD.MULT R0 LR9 {{ cr.pooled }} ; DEC LR8 1 ;;
    SUB LR4 LR8 CR1 ; BGE.S LR9 LR8 vertical_single ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR6 {{ one }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.pooled }} ;;
    BGE.S LR9 LR8 vertical_last ;;
{% for tap in range(k - 2) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR6 {{ one }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.pooled }}{% if not loop.last %} ; BGE.S LR9 LR4 vertical_last{% endif %} ;;
{% endfor %}
vertical_last:
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR6 {{ one }} ; B vertical_store ;;
vertical_single:
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR6 {{ one }} ;;
vertical_store:
    BEQ LR5 {{ cr.yend }} vertical_tail ; INC.MODP2 LR6 CR1 7 ; INC LR5 {{ stride }} ;;
    BNE LR6 CR0 vertical_y ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR15 ;;
    INC LR15 1 ; B vertical_y ;;
vertical_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ qo }} {{ cr.out0 }} LR15 ;;
    BEQ LR15 {{ cr.last_output }} done ; INC LR15 1 ;;
    BEQ LR7 {{ cr.xend }} plane ; INC LR7 {{ stride }} ;;
    B column ;;
done:
    HALT ;;
