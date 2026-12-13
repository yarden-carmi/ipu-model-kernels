{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set slab_rows = (in0_d2 * in0_d3 + 127) // 128 %}
{% set width_rows = w // 128 %}
{% set width_lanes = w % 128 %}
{% set slab_tail = (-in0_d2 * in0_d3) % 128 %}
{% set aligned = w % 16 == 0 and slab_tail % 16 == 0 and k <= 16 %}
{% set right = k - 1 - padding %}
{% set packed_y = stride == 1 and out0_d1 == h and 0 <= right <= 3 and padding <= 3 and 0 < h % 128 <= 127 - right %}
{% set last_tile = h + right - 1 %}
{% set dest = 'LR11' if packed_y else 'LR0' %}
{% set slab_size = in0_d2 * in0_d3 %}
{% set scan = namespace(period=0) %}
{% if packed_y and aligned and w < slab_size %}
{% for n in range(1, 17) %}
{% if scan.period == 0 and n * w % slab_size == 0 %}{% set scan.period = n %}{% endif %}
{% endfor %}
{% endif %}
{% set period = scan.period %}
{% set row_step = period * w // slab_size * slab_rows %}
{% set phased = period > 0 and h >= 128 + period and row_step <= 127 and 128 * w % slab_size < 127 * 32 %}
{% set tail_phase_end = h - period %}
{% set phased_tail = phased and tail_phase_end >= 128 + period and tail_phase_end * w % slab_size < 127 * 32 and tail_phase_end * w // slab_size * slab_rows < 127 * 32 %}
{% set phase_span = slab_size // ([period, 1] | max) %}
{% set phase_seam_check = phased and 1 < row_step and k <= phase_span <= 127 %}
{% set phase_split = phase_seam_check and k >= 6 %}
{% set used_rows = ((channels * h * w + slab_size - 1) // slab_size - 1) * slab_rows + ((channels * h * w - 1) % slab_size) // 128 + 1 %}
{% set cache_max = phase_split and k == 7 and padding == 3 and channels == 1 and 2 <= used_rows <= 512 and used_rows <= in0_d0 * in0_d1 * slab_rows %}
{% set tile_phases = cache_max and period == k and h > 128 + period and h + right < 256 and 128 * w // slab_size * slab_rows < 512 %}

{% macro horizontal_tap(first, last, target, prepare=false) %}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} {{ dest }} {{ one }}{% if not first %} ; INC LR3 1{% endif %}{% if last and prepare %} ; INC.MODP2 LR10 CR1 7{% endif %}{% if last and target %} ; B {{ target }}{% endif %} ;;
{% endmacro %}

{% macro save_horizontal(wrap, prepared=false) %}
{% if packed_y %}
{% if prepared %}
    SET LR10 LR11 ;;
    INC.MODP2 LR10 CR1 7 ;;
horizontal_prepared:
    BGE.S LR11 {{ cr.height }}.H horizontal_pad ;;
{% else %}
    BGE.S LR11 {{ cr.height }}.H horizontal_pad ; SET LR10 LR11 ;;
    INC.MODP2 LR10 CR1 7 ;;
{% endif %}
    BNE LR10 CR0 advance_{{ wrap }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR11 ;;
advance_{{ wrap }}:
    ADD LR13 LR13 {{ cr.width }}.L{% if width_rows %} ; INC LR4 {{ width_rows }}{% endif %}{% if width_lanes %} ; INC LR5 {{ width_lanes }}{% endif %} ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.pooled }} LR11 ; ADD LR13 LR13 {{ cr.width }}.L{% if width_rows %} ; INC LR4 {{ width_rows }}{% endif %}{% if width_lanes %} ; INC LR5 {{ width_lanes }}{% endif %} ; BGE.S LR11 {{ cr.height }}.H horizontal_finish ;;
{% endif %}
    BGE.S LR13 {{ cr.slab }} {{ wrap }} ; INC LR11 1 ;;
{% endmacro %}

{# The merge-view cursor skips the physical tail of each stored slab. #}
{% macro step(row, lane, pos, tag) %}
    INC.MODP2 {{ lane }} CR1 7 ; INC {{ pos }} 1 ; BEQ LR10 LR8 horizontal_store ;;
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

{% if cache_max %}
{# Cache horizontal maxima in physical row order. Mask taps outside each
   physical row so adjacent rows cannot affect its quantization scale.
   Windows crossing a physical row, slab, or X edge use direct reduction. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% for _ in range(used_rows // 127) %}
    INC LR9 127 ;;
{% endfor %}
{% if used_rows % 127 %}
    INC LR9 {{ used_rows % 127 }} ;;
{% endif %}
    SET LR4 {{ cr.height }}.L ;;
    INC LR4 3 ;;
cache_row:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 3 ; INC LR6 3 ;;
{% for tap in range(7) %}
    MULT.RC.VE LR5 CR1 0 LR6 {{ full }} {{ q }} ; ACC.MAX{% if loop.first %}.FIRST{% endif %}{% if not loop.first %} ; INC LR5 1 ; DEC LR6 1{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR4{% endif %} ;;
{% endfor %}
    INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 LR9 cache_row ;;
{% endif %}
{% if tile_phases %}
{# Within a Y tile, visit the merge-view phases separately. The physical
   lane and slab offset are invariant along a phase, including at X edges. #}
{% macro bump(reg, n) %}
{% for _ in range(n // 127) %}
    INC {{ reg }} 127 ;;
{% endfor %}
{% if n % 127 %}
    INC {{ reg }} {{ n % 127 }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
    DEC LR7 {{ padding }} ;;
column:
    SET LR1 LR7 ; SET LR8 LR7 ; BGE.S LR7 CR0 tile_clip_right ;;
    SET LR1 CR0 ;;
tile_clip_right:
    INC LR8 {{ k }} ;;
    BLE.S LR8 {{ cr.width }}.L tile_clipped ;;
    SET LR8 {{ cr.width }}.L ;;
tile_clipped:
    SUB LR8 LR8 LR1 ; SET LR2 {{ cr.lanes }}.L ; SET LR4 CR0 ;;
    SET LR13 LR1 ; B tile_locate ;;
tile_second:
    SET LR2 {{ cr.height }}.L ; SET LR4 CR0 ; SET LR13 LR1 ;;
    {{ bump('LR4', 128 * w // slab_size * slab_rows) }}
    {{ bump('LR13', 128 * w % slab_size) }}
tile_locate:
    SET LR6 CR0 ;;
    BLT.S LR13 {{ cr.slab }} tile_locate_lane ;;
    SUB LR13 LR13 {{ cr.slab }} ; ADD LR4 LR4 LR14 ;;
tile_locate_lane:
    SET LR5 LR13 ;;
tile_initial_carry:
    BLT.S LR5 {{ cr.lanes }}.L tile_phase ;;
    DEC LR5 128 ; INC LR4 1 ; B tile_initial_carry ;;
tile_phase:
    SET LR11 LR6 ; SET LR9 LR4 ; BEQ LR2 {{ cr.lanes }}.L tile_check ;;
    ADD LR11 LR11 {{ cr.lanes }}.L ;;
tile_check:
    ADD LR3 LR5 LR8 ; ADD LR10 LR13 LR8 ; BNE LR8 {{ cr.lanes }}.H tile_direct_init ;;
    BGT.S LR3 {{ cr.lanes }}.L tile_direct_init ;;
    BGT.S LR10 {{ cr.slab }} tile_direct_init ;;
    ADD LR9 LR9 {{ cr.height }}.L ; SET LR3 LR5 ; SET LR10 LR2 ;;
    INC LR9 3 ; INC LR3 3 ; DEC LR10 {{ period }} ;;
    LD.MULT R0 LR9 {{ cr.pooled }} ; BGE.S LR11 LR10 tile_cached_last ;;
    {# Leave the final sample to a non-prefetching word. The backedge
       tests the previous Y, before the bundled destination increment. #}
    DEC LR11 {{ period }} ; DEC LR10 {{ 2 * period }} ;;
tile_cached:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR11 {{ one }} ; INC LR11 {{ period }} ; INC LR9 {{ row_step }} ; LD.MULT R0 LR9 {{ cr.pooled }} ; BLT.S LR11 LR10 tile_cached ;;
    INC LR11 {{ period }} ;;
tile_cached_last:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR11 {{ one }} ; BNE LR11 {{ cr.height }}.H tile_next_phase ;;
{% for _ in range(right) %}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR11 {{ one }} ; INC LR11 1 ;;
{% endfor %}
    B tile_next_phase ;;
tile_direct_init:
    SET LR12 {{ cr.slab }} ;;
    SUB LR12 LR12 LR13 ;;
    ADD LR12 LR12 LR5 ; ADD LR10 LR5 LR8 ; BNE LR8 {{ cr.lanes }}.H tile_direct ;;
    BGT.S LR10 LR12 tile_direct ;;
{# The full-width physical seam needs both rows but no gap adjustment:
   EE continues straight into R1. Keep its seven taps in a fixed bundle. #}
    B tile_pair_direct ;;
tile_pair_next:
    INC LR11 {{ period }} ; INC LR9 {{ row_step }} ;;
    BGE.S LR11 LR2 tile_next_phase ;;
tile_pair_direct:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR3 LR9 ;;
    INC LR3 1 ; LD.MULT R1 LR3 {{ cr.in0 }} ;;
{% for tap in range(k) %}
    MULT.EE {{ 'LR5' if loop.first else 'LR3' }} CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR11 {{ one }} ; {% if loop.first %}SET LR3 LR5{% else %}INC LR3 1{% endif %}{% if loop.last %} ; BLT.S LR11 {{ cr.height }}.H tile_pair_next{% endif %} ;;
{% endfor %}
{% if right %}
    SET LR10 {{ cr.height }}.H ;;
    INC LR10 {{ right }} ;;
    BLT.S LR11 LR10 tile_pair_direct ; INC LR11 1 ;;
{% endif %}
    B tile_next_phase ;;
tile_direct:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR3 LR9 ; ADD LR10 LR5 LR8 ;;
    INC LR3 1 ; BGT.S LR10 LR12 tile_load_pair ;;
    BLE.S LR10 {{ cr.lanes }}.L tile_first_tap ;;
tile_load_pair:
    LD.MULT R1 LR3 {{ cr.in0 }} ;;
tile_first_tap:
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR11 {{ one }} ; SET LR3 LR5 ; SET LR10 CR1 ;;
tile_more_taps:
    INC LR3 1 ; BEQ LR10 LR8 tile_direct_done ;;
    BNE LR3 LR12 tile_next_tap ;;
    SET LR3 {{ cr.lanes }}.L ;;
tile_next_tap:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR11 {{ one }} ; INC LR10 1 ; B tile_more_taps ;;
tile_direct_done:
{% if right %}
    BGE.S LR11 {{ cr.height }}.H tile_direct_halo ;;
{% endif %}
    INC LR11 {{ period }} ; INC LR9 {{ row_step }} ;;
    BLT.S LR11 LR2 tile_direct ;;
    B tile_next_phase ;;
{% if right %}
tile_direct_halo:
    SET LR10 {{ cr.height }}.H ;;
    INC LR10 {{ right }} ;;
    BLT.S LR11 LR10 tile_direct ; INC LR11 1 ;;
{% endif %}
tile_next_phase:
    INC LR6 1 ; ADD LR13 LR13 {{ cr.width }}.L ;;
    BEQ LR6 {{ cr.lanes }}.H tile_store{% if width_rows %} ; INC LR4 {{ width_rows }}{% endif %}{% if width_lanes %} ; INC LR5 {{ width_lanes }}{% endif %} ;;
    BLT.S LR13 {{ cr.slab }} tile_initial_carry ;;
    SUB LR13 LR13 {{ cr.slab }} ; INC LR5 {{ slab_tail }} ; B tile_initial_carry ;;
tile_store:
    SET LR11 LR2 ;;
    DEC LR11 1 ; BNE LR2 {{ cr.lanes }}.L tile_store_last ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR11 ; B tile_second ;;
tile_store_last:
    INC LR11 {{ right }} ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ q }} {{ cr.pooled }} LR11 ;;
{% else %}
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
    BLT.S LR8 {{ cr.width }}.L horizontal_start ;;
    SET LR8 {{ cr.width }}.L ;;
horizontal_start:
    ADD LR13 LR13 LR10 ; SUB LR8 LR8 LR10 ;;
    B normalize_row ;;
locate_horizontal:
    SET LR4 LR12 ; SET LR5 LR13 ;;
{% if slab_rows <= 32 %}
{% for _ in range(slab_rows - 1) %}
    BLT.S LR5 {{ cr.lanes }}.L horizontal_begin ;;
    DEC LR5 128 ; INC LR4 1 ;;
{% endfor %}
{% else %}
locate_row:
    BLT.S LR5 {{ cr.lanes }}.L horizontal_begin ;;
    DEC LR5 128 ; INC LR4 1 ; B locate_row ;;
{% endif %}
horizontal_begin:
{% if aligned %}
    {# Both kinds of boundary lie at residue zero modulo 16.  A full
       window within that group stays contiguous for every logical Y. #}
    SET LR6 CR0 ; SET LR9 CR0 ; BNE LR8 {{ cr.lanes }}.H horizontal_row ;;
    INC.MODP2 LR6 LR5 4 ; INC LR9 {{ 17 - k }} ;;
    BGE.S LR6 LR9 {{ 'phase_seam_start' if phase_seam_check else 'horizontal_row' }} ;;
{% if packed_y %}
{% if phased %}
{% if phased_tail %}
    BEQ LR11 CR0 phase_dispatch ;;
    BNE LR11 {{ cr.lanes }}.L aligned_dispatch ;;
phase_dispatch:
{% else %}
    BNE LR11 CR0 aligned_dispatch ;;
{% endif %}
    DEC LR6 4 ;;
    BLT.S LR6 CR0 phase_vector ;;
    {% if period == k %}
    DEC LR6 3 ;;
    BLT.S LR6 CR0 phase_shifted_init ;;
    {% endif %}
    B phase_scalar ;;
aligned_dispatch:
{% endif %}
    DEC LR6 4 ;;
    BLT.S LR6 CR0 aligned_vector ;;
{% endif %}
    B aligned_row ;;
{% if phased %}
{% if phase_seam_check %}
{# Every logical row starts at a multiple of phase_span in its slab.
   A window inside one such group can cross a physical row, but not a slab gap. #}
phase_seam_start:
{% if phased_tail %}
    BEQ LR11 CR0 phase_seam_init ;;
    BNE LR11 {{ cr.lanes }}.L horizontal_row ;;
{% else %}
    BNE LR11 CR0 horizontal_row ;;
{% endif %}
phase_seam_init:
    SET LR6 LR7 ; SET LR9 CR0 ;;
    INC LR9 {{ phase_span }} ;;
phase_seam_mod:
    BLT.S LR6 LR9 phase_seam_test ;;
    DEC LR6 {{ phase_span }} ; B phase_seam_mod ;;
phase_seam_test:
    {# The slab check applies to every phase. Starts at residues 13–15
       are legal cyclic offsets, even if the window needs the next row. #}
    INC LR6 {{ k - 1 }} ;;
    BGE.S LR6 LR9 horizontal_row ; SET LR6 CR0 ; SET LR9 CR0 ;;
    INC.MODP2 LR6 LR5 4 ; INC LR9 13 ;;
{% if phase_split and not cache_max %}
    BGE.S LR6 LR9 phase_seam_vector ; DEC LR6 10 ;;
    BLT.S LR6 CR0 phase_scalar ;;
    BEQ LR6 CR0 phase_split_three ;;
    B phase_split_two ;;
phase_seam_vector:
{% else %}
    BLT.S LR6 LR9 phase_scalar ;;
{% endif %}
    SET LR8 {{ cr.lanes }}.L ; B phase_wrapped ;;
{% endif %}
{# Within a phase the logical cursor returns to the same slab offset and
   physical lane. Fill each eligible Y tile out of order via the AGG
   destination. Leave the last period to the ordinary loop so the phase
   prefetch stays in bounds and the ordinary loop can fill the bottom halo. #}
{% macro phase_loop(vector, label, shifted=false, wrapped=false, split=0) %}
{% macro vector_trip(target, extra=0) %}
    MULT.RC.VE LR5 CR1 0 {{ 'LR3' if shifted else 'LR0' }} {{ full }} {{ q }} ; AGG.MAX.FIRST LR11 {{ cr.yend }}.{{ 'H' if shifted else 'L' }} ; INC LR11 {{ period }} ; INC LR9 {{ row_step - extra }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; BLT.S LR11 LR10 {{ target }} ;;
{% endmacro %}
{{ label }}:
{% if phased_tail %}
    SET LR12 LR11 ; SET LR6 CR0 ; SET LR10 {{ cr.lanes }}.L ; BEQ LR11 CR0 {{ label }}_limit ;;
    SET LR10 {{ cr.height }}.L ;;
    DEC LR10 {{ period }} ;;
{{ label }}_limit:
{% else %}
    SET LR6 CR0 ; SET LR10 {{ cr.lanes }}.L ;;
{% endif %}
    {# The one-word paths test LR11 before incrementing it. #}
    DEC LR10 {{ period * (2 if vector or cache_max else 1) }} ;;
{{ label }}_start:
{% if phased_tail %}
    ADD LR11 LR12 LR6 ; SET LR9 LR4 ;;
{% else %}
    SET LR11 LR6 ; SET LR9 LR4 ;;
{% endif %}
{% if vector %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR11 {{ period }} ;;
{% if wrapped %}
    {# A seam-capable phase only needs slot one if its active taps
       actually cross the physical row boundary. #}
    ADD LR3 LR5 {{ cr.lanes }}.H ;;
    BGT.S LR3 {{ cr.lanes }}.L {{ label }}_trip ;;
{{ label }}_single:
    {{ vector_trip(label ~ '_single') }}
    B {{ label }}_next ;;
{% endif %}
{% elif cache_max %}
    ADD LR3 LR5 {{ cr.lanes }}.H ;;
    BGT.S LR3 {{ cr.lanes }}.L {{ label }}_seam ;;
    ADD LR9 LR9 {{ cr.height }}.L ; SET LR3 LR5 ; DEC LR11 {{ period }} ;;
    INC LR9 3 ; INC LR3 3 ; LD.MULT R0 LR9 {{ cr.pooled }} ;;
{% else %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 {{ period }} ;;
{% endif %}
{{ label }}_trip:
{% if not vector and cache_max %}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR11 {{ one }} ; INC LR11 {{ period }} ; INC LR9 {{ row_step }} ; LD.MULT R0 LR9 {{ cr.pooled }} ; BLT.S LR11 LR10 {{ label }}_trip ;;
    B {{ label }}_next ;;
{{ label }}_seam:
    LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 {{ period }} ; INC LR10 {{ period }} ;;
{{ label }}_seam_trip:
{% for tap in range(k) %}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR11 {{ one }}{% if loop.first %} ; SET LR3 LR5 ; INC LR9 1 ; INC LR11 {{ period }} ; LD.MULT R1 LR9 {{ cr.in0 }}{% else %} ; INC LR3 1{% endif %}{% if loop.last %} ; INC LR9 {{ row_step - 1 }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR11 LR10 {{ label }}_seam_trip{% endif %} ;;
{% endfor %}
    DEC LR10 {{ period }} ;;
{% elif split %}
    {# Scalar prefix ends at a legal cyclic start; reduce the remaining
       taps in one word. The prefix words also supply both cyclic slots. #}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR11 {{ one }} ; SET LR3 LR5 ; INC LR11 {{ period }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR11 {{ one }} ; INC LR3 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR8 ;;
{% if split == 3 %}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR11 {{ one }} ; INC LR3 1 ;;
{% endif %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR11 {{ cr.width if split == 3 else cr.xend }}.H ; INC LR3 1 ; INC LR9 {{ row_step - 1 }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR11 LR10 {{ label }}_trip ;;
{% elif wrapped %}
    {# Slot zero was prefetched; supply the physical row across the seam. #}
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR8 ;;
    {{ vector_trip(label ~ '_trip', 1) }}
{% elif vector %}
    {{ vector_trip(label ~ '_trip') }}
{% else %}
{% for tap in range(k) %}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR11 {{ one }}{% if loop.first %} ; SET LR3 LR5 ; INC LR11 {{ period }}{% if phase_seam_check %} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.in0 }}{% endif %}{% else %} ; INC LR3 1{% endif %}{% if loop.last %} ; INC LR9 {{ row_step - (1 if phase_seam_check else 0) }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR11 LR10 {{ label }}_trip{% endif %} ;;
{% endfor %}
{% endif %}
{{ label }}_next:
{% if period == k %}
    {# Reuse the kernel-size half of lanes as the phase bound. #}
    INC LR6 1 ;;
    BGE.S LR6 {{ cr.lanes }}.H {% if shifted %}phase_shifted_finish{% else %}phase_finish{% endif %} ;;
{% else %}
    INC LR6 1 ; SET LR3 CR0 ;;
    INC LR3 {{ period }} ;;
    BGE.S LR6 LR3 {% if shifted %}phase_shifted_finish{% else %}phase_finish{% endif %} ;;
{% endif %}
    ADD LR13 LR13 {{ cr.width }}.L{% if width_rows %} ; INC LR4 {{ width_rows }}{% endif %}{% if width_lanes %} ; INC LR5 {{ width_lanes }}{% endif %} ;;
    BLT.S LR13 {{ cr.slab }} {{ label }}_carry ;;
    SUB LR13 LR13 {{ cr.slab }}{% if slab_tail %} ; INC LR5 {{ slab_tail }}{% endif %} ;;
{{ label }}_carry:
    BLT.S LR5 {{ cr.lanes }}.L {{ label }}_start ;;
    DEC LR5 128 ; INC LR4 1 ; B {{ label }}_carry ;;
{% endmacro %}
    {{ phase_loop(false, 'phase_scalar') }}
{% if phase_split and not cache_max %}
phase_split_three:
    SET LR8 {{ cr.lanes }}.L ; B phase_three ;;
phase_split_two:
    SET LR8 {{ cr.lanes }}.L ; B phase_two ;;
    {{ phase_loop(false, 'phase_three', split=3) }}
    {{ phase_loop(false, 'phase_two', split=2) }}
{% endif %}
    {{ phase_loop(true, 'phase_vector') }}
{% if phase_seam_check %}
    {{ phase_loop(true, 'phase_wrapped', wrapped=true) }}
{% endif %}
phase_shifted_init:
    DEC LR5 3 ; SET LR3 CR0 ;;
    INC LR3 3 ; B phase_shifted ;;
    {{ phase_loop(true, 'phase_shifted', true) }}
phase_shifted_finish:
    INC LR5 3 ; B phase_finish ;;
phase_finish:
{% if phase_seam_check %}
    SET LR8 {{ cr.lanes }}.H ;;
{% endif %}
{% if phased_tail %}
    BNE LR12 CR0 phase_tail_finish ;;
{% endif %}
    SET LR11 CR0 ;;
    INC LR11 127 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR11 ;;
    INC LR11 1 ; SET LR12 LR1 ; ADD LR13 LR2 LR7 ;;
{% macro phase_relocate(y) %}
{% for _ in range((y * w // slab_size * slab_rows) // 127) %}
    INC LR12 127 ;;
{% endfor %}
{% if (y * w // slab_size * slab_rows) % 127 %}
    INC LR12 {{ (y * w // slab_size * slab_rows) % 127 }} ;;
{% endif %}
{% for _ in range((y * w % slab_size) // 127) %}
    INC LR13 127 ;;
{% endfor %}
{% if (y * w % slab_size) % 127 %}
    INC LR13 {{ (y * w % slab_size) % 127 }} ;;
{% endif %}
    B normalize_row ;;
{% endmacro %}
    {{ phase_relocate(128) }}
{% if phased_tail %}
phase_tail_finish:
    SET LR11 {{ cr.height }}.L ; SET LR12 LR1 ; ADD LR13 LR2 LR7 ;;
    DEC LR11 {{ period }} ;;
    {{ phase_relocate(tail_phase_end) }}
{% endif %}
{% endif %}
{% macro aligned_loop(vector, label) %}
{{ label }}:
{% if vector %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR10 LR11 ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST {{ dest }} {{ cr.yend }}.L ; INC.MODP2 LR10 CR1 7 ; BGE.S LR11 {{ cr.height }}.H horizontal_pad ;;
{% elif packed_y %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR3 LR5 ; SET LR10 LR11 ;;
{% for tap in range(k) %}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} {{ dest }} {{ one }}{% if not loop.first %} ; INC LR3 1{% endif %}{% if loop.last %} ; INC.MODP2 LR10 CR1 7 ; BGE.S LR11 {{ cr.height }}.H horizontal_pad{% endif %} ;;
{% endfor %}
{% else %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR3 LR5 ;;
{% for tap in range(k) %}
    {{ horizontal_tap(loop.first, loop.last, '') }}
{% endfor %}
{% endif %}
{% if packed_y %}
    BNE LR10 CR0 advance_{{ label }} ; ADD LR13 LR13 {{ cr.width }}.L{% if width_rows %} ; INC LR4 {{ width_rows }}{% endif %}{% if width_lanes %} ; INC LR5 {{ width_lanes }}{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR11 ;;
advance_{{ label }}:
    BGE.S LR13 {{ cr.slab }} {{ label }}_wrap ; INC LR11 1 ;;
{% else %}
    {{ save_horizontal(label ~ '_wrap') }}
{% endif %}
{% if width_lanes %}
    BLT.S LR5 {{ cr.lanes }}.L {{ label }} ;;
    DEC LR5 128 ; INC LR4 1 ; B {{ label }} ;;
{% else %}
    B {{ label }} ;;
{% endif %}
{{ label }}_wrap:
    SUB LR13 LR13 {{ cr.slab }}{% if slab_tail %} ; INC LR5 {{ slab_tail }}{% endif %} ;;
{% if w >= in0_d2 * in0_d3 %}
    BGE.S LR13 {{ cr.slab }} {{ label }}_wrap ;;
{{ label }}_wrap_carry:
    BLT.S LR5 {{ cr.lanes }}.L {{ label }} ;;
    DEC LR5 128 ; INC LR4 1 ; B {{ label }}_wrap_carry ;;
{% else %}
{% for _ in range(1 + (width_lanes + slab_tail) // 128) %}
    BLT.S LR5 {{ cr.lanes }}.L {{ label }} ;;
    DEC LR5 128 ; INC LR4 1 ;;
{% endfor %}
    B {{ label }} ;;
{% endif %}
{% endmacro %}
    {{ aligned_loop(false, 'aligned_row') }}
{% if packed_y %}
    {{ aligned_loop(true, 'aligned_vector') }}
{% endif %}
{% else %}
    B horizontal_row ;;
{% endif %}
{# Move the physical cursor with the logical row, relocating only at slab tails. #}
horizontal_carry:
    DEC LR5 128 ; INC LR4 1 ;;
horizontal_row:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR3 LR5 ; SET LR6 LR13 ;;
    INC LR3 {{ k - 1 }} ; INC LR6 {{ k - 1 }} ; SET LR9 LR4 ; BNE LR8 {{ cr.lanes }}.H horizontal_clipped ;;
    BGE.S LR6 {{ cr.slab }} horizontal_clipped ; INC LR9 1 ;;
    BLT.S LR3 {{ cr.lanes }}.L horizontal_contiguous ;;
    {# EE indexes R1 at 128-255; a physical seam without a slab gap
       needs only the second load, not a boundary check for each tap. #}
    LD.MULT R1 LR9 {{ cr.in0 }} ;;
horizontal_contiguous:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST {{ dest }} {{ one }} ; SET LR3 LR5{% if packed_y %} ; SET LR10 LR11{% endif %} ;;
{% for tap in range(1, k) %}
    {{ horizontal_tap(false, loop.last, 'horizontal_prepared' if packed_y else 'horizontal_store', packed_y) }}
{% endfor %}
horizontal_clipped:
    SET LR3 LR5 ; SET LR6 LR13 ; SET LR9 LR4 ;;
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST {{ dest }} {{ one }} ; SET LR10 CR1 ;;
{% for tap in range(1, k) %}
    {{ step('LR9', 'LR3', 'LR6', tap) }}
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX {{ dest }} {{ one }} ; INC LR10 1 ;;
{% endfor %}
horizontal_store:
    {{ save_horizontal('wrap_horizontal', true) }}
{% if width_lanes %}
    BLT.S LR5 {{ cr.lanes }}.L horizontal_row ;;
    B horizontal_carry ;;
{% else %}
    B horizontal_row ;;
{% endif %}
wrap_horizontal:
    B normalize_row ;;
    {{ normalize('row', 'locate_horizontal') }}
{% if packed_y %}
{# Repeat the last horizontal maximum for the right-hand Y halo. #}
horizontal_pad:
    SET LR10 {{ cr.height }}.H ;;
{% if right %}
    INC LR10 {{ right }} ;;
    BGE.S LR11 LR10 horizontal_pack_tail ;;
    INC LR11 1 ; B horizontal_begin ;;
horizontal_pack_tail:
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ q }} {{ cr.pooled }} LR11 ; ADD LR13 LR13 {{ cr.width }}.L ;;
{% endif %}
horizontal_finish:
    BNE LR7 {{ cr.xend }}.L vertical_setup ;;
    BLT.S LR7 CR0 normalize_plane ;;
    SUB LR13 LR13 LR7 ;;
    {{ normalize('plane', 'save_plane') }}
save_plane:
    SET LR1 LR12 ; SET LR2 LR13 ;;
{% endif %}

{# Keep independent scales for horizontal maxima, then reduce directly into
   the consumer's Y lanes. The same column scratch is reused for every X. #}
vertical_setup:
{% if packed_y %}
{# The horizontal maxima are packed by Y; adjacent cyclic slots supply
   the halo between tiles. Mask only the top edge, not internal seams. #}
{% macro vertical_vector(top) %}
    SET LR5 LR6 ; SET LR10 CR0 ;;
{% if padding %}
    DEC LR5 {{ padding }}{% if top %} ; INC LR10 {{ padding }}{% endif %} ;;
{% endif %}
{% for tap in range(k) %}
    MULT.RC.VE LR5 CR1 0 {% if top and tap < padding %}LR10{% else %}LR0{% endif %} {{ full }} {{ q }} ; ACC.MAX{% if loop.first %}.FIRST{% endif %}{% if not loop.first %} ; INC LR5 1{% if top and tap < padding %} ; DEC LR10 1{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR8 {{ cr.height }}.H ; SET LR6 CR0 ; SET LR3 {{ cr.lanes }}.L ;;
    SET LR11 CR0 ; SET LR9 LR3{% if right %} ; INC LR8 {{ right }}{% endif %} ;;
    INC LR11 {{ [127, last_tile] | min }} ; LD.MULT.CYCLIC LR11 {{ cr.pooled }} LR6 ;;
{% if h > 128 %}
    ADD LR4 LR11 LR3 ;;
    BLT.S LR4 LR8 vertical_top_load ;;
    SET LR4 LR8 ;;
vertical_top_load:
    LD.MULT.CYCLIC LR4 {{ cr.pooled }} LR9 ;;
{% endif %}
    {{ vertical_vector(true) }}
{% if h > 128 %}
    B vertical_vector_full ;;
vertical_vector_next:
    BEQ LR11 LR8 vertical_vector_run ; ADD LR4 LR11 LR3 ;;
    BLT.S LR4 LR8 vertical_vector_load ;;
    SET LR4 LR8 ;;
vertical_vector_load:
    LD.MULT.CYCLIC LR4 {{ cr.pooled }} LR9 ;;
vertical_vector_run:
    {{ vertical_vector(false) }}
    BEQ LR11 LR8 vertical_tail ;;
vertical_vector_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR15 ; SET LR11 LR4 ; INC.MODP2 LR6 LR3 9 ;;
    INC LR15 1 ; INC.MODP2 LR9 LR3 9 ; B vertical_vector_next ;;
{% endif %}
{% else %}
    {# Non-packed geometries keep one horizontal maximum per scratch row.
       This fallback gathers those rows into the fixed Y-lane output layout.
       The packed path above instead reduces a whole Y tile on the lanes. #}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR12 {{ cr.height }}.L ;;
    DEC LR12 {{ k - 1 }} ;;
{% if stride == 1 %}    DEC LR12 1 ; SET LR3 CR0 ;;
    INC LR3 127 ;;{% endif %}
{% if padding %}    DEC LR5 {{ padding }} ;;{% endif %}
vertical_y:
    BLT.S LR5 CR0 vertical_edge ;;
{% if stride == 1 %}    BGT.S LR5 LR12 vertical_edge ; SET LR9 LR5 ;;
vertical_interior:
{% else %}    BGE.S LR5 LR12 vertical_edge ; SET LR9 LR5 ;;
{% endif %}
    LD.MULT R0 LR9 {{ cr.pooled }} ;;
{% macro vertical_tap(first, last) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR6 {{ one }}{% if not last %} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.pooled }}{% elif stride == 1 %} ; BGE.S LR5 LR12 vertical_store{% else %} ; B vertical_store{% endif %} ;;
{% endmacro %}
{% for tap in range(k) %}
    {{ vertical_tap(loop.first, loop.last) }}
{% endfor %}
{% if stride == 1 %}
    INC.MODP2 LR6 CR1 7 ; INC LR5 1 ; BNE LR6 LR3 vertical_interior_next ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR15 ;;
    INC LR15 1 ;;
vertical_interior_next:
    SET LR9 LR5 ; B vertical_interior ;;
{% endif %}
vertical_edge:
    SET LR9 LR5 ; SET LR8 LR5 ;;
    INC LR8 {{ k }} ;;
    BLT.S LR8 {{ cr.height }}.L vertical_clip_top ;;
    SET LR8 {{ cr.height }}.L ;;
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
    BEQ LR5 {{ cr.yend }}.H vertical_tail ; INC.MODP2 LR6 CR1 7 ; INC LR5 {{ stride }} ;;
    BNE LR6 CR0 vertical_y ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR15 ;;
    INC LR15 1 ; B vertical_y ;;
{% endif %}
vertical_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ qo }} {{ cr.out0 }} LR15 ;;
    BEQ LR15 {{ cr.last_output }} done ; INC LR15 1 ;;
    {% if not tile_phases %}BEQ LR7 {{ cr.xend }}.L plane ; {% endif %}INC LR7 {{ stride }} ;;
    B column ;;
done:
    HALT ;;
