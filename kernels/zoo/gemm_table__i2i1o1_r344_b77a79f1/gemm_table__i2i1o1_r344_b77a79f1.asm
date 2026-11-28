{% set chunks = (in0_d2 + 127) // 128 %}
{% set skipfull = n // 128 %}
{% set shift = n % 128 %}
{% set tiles = (n + shift + 127) // 128 %}
{% set act = 'generic' if act_out0 == 'silu' else act_out0 %}
{% set step = m % in0_d2 %}
{% set periodic = in0_d2 == 192 and step in [64, 128] and m % 128 == 0 and k % 24 == 0 and shift == 0 %}
{% set span = 16 if k % 48 == 0 else 8 %}
{% set granule = 16 %}
{% set schedule = namespace(period=0) %}
{% if chunks == 2 and in0_d2 % granule == 0 and m % granule == 0 and m <= 4 * granule %}
{% for length in range(1, 17) %}
{% if not schedule.period and (length * m) % in0_d2 == 0 %}
{% set schedule.period = length %}
{% endif %}
{% endfor %}
{% endif %}
{% set grouped = schedule.period and k % schedule.period == 0 %}
{% set packed = in0_d2 == 240 and m == 64 and k % 15 == 0 and k <= 240 %}
{% set selective = not periodic and not packed and not grouped and chunks == 2 and m >= in0_d2 and m % in0_d2 %}
{% macro fetch() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0{% endmacro %}
{% macro mac(src, accum='ADD') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ accum }}
{%- endmacro %}
{% macro copy(qf, accum='ADD.FIRST') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.{{ accum }}
{%- endmacro %}
{% macro store(base, offset, fn, ds) %}
    ACTIVATE.QUANTIZE {{ fn }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ base }} {{ offset }}
{%- endmacro %}
{% macro gather_phase(phase) %}
# Eight adjacent pixels share this scratch row. Taking every
# third tap keeps its source lane fixed and advances by a multiple of four
# physical rows for the supported geometry.
gather_phase_{{ phase }}:
    SET LR6 LR10 ; SET LR15 CR0 ; SET LR12 LR7 ;;
    INC LR15 {{ k // (3 * span) }}{% if phase %} ; DEC LR12 {{ phase * 64 }}{% endif %} ;;
gather_period_{{ phase }}:
{% for tap in range(3) %}
{% set flat = phase * 64 + tap * m %}
    SET LR0 {{ cr.lane_or_indices_lo }} ; SET LR1 {{ cr.skip_tail }} ; SET LR5 LR6 ;;
    ADDB LRD0 LR12 ; SET LR2 {{ cr.lane_or_indices_lo }} ; SET LR3 {{ cr.skip_tail }} ;;
{% if (flat // 192) * 2 + (flat % 192) // 128 %}
    INC LR5 {{ (flat // 192) * 2 + (flat % 192) // 128 }} ;;
{% endif %}
    LD.MULT R0 LR5 {{ cr.in0 }}{% if flat % 192 == 64 %} ; ADDBI LRD0 64{% endif %} ;;
{% for j in range(span) %}
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0{% if not loop.first %} ; ADDBI LRD2 8{% endif %}{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 {{ m // 32 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ cr.full if span == 16 else cr.stride }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR11 ; INC LR11 1{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR6 {{ span * (m // 32) }} ; DEC LR15 1 ; BNE LR15 CR1 gather_period_{{ phase }} ;;
    B gather_next ;;
{% endmacro %}
{% macro packed_period(final=false) %}
# One activation load serves a span of taps for this pixel. Coefficients stream
# one word ahead in the same tap order used by the gather.
{% for tap in range(3) %}
    LD.MULT R0 LR5 {{ cr.tmp }} ; INC LR5 1 ; SET LR12 LR7 ;;
{% for j in range(span) %}
{% set split = (tap == 2 and j % 8 != 0) or (tap == 1 and j % 8 == 3) %}
{% set last = tap == 2 and loop.last %}
    {{ mac('LR12') }} ; {{ fetch() }}{% if not loop.first %} ; INC LR12 8{% endif %} ;;
{% if split %}
    {{ mac('LR12') }}{% if not final or not last %} ; {{ fetch() }}{% endif %}{% if last and not final %} ; DEC LR10 1 ; BNE LR10 CR1 packed_loop{% endif %} ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endmacro %}
{% macro advance_lane(delta) %}
{% if delta > 0 %} ; INC LR12 {{ delta }}{% elif delta < 0 %} ; DEC LR12 {{ -delta }}{% endif %}
{%- endmacro %}
{% macro compact_macs(split, final=false) %}
{% for j in range(k // 15) %}
    {{ mac('LR12') }} ; {{ fetch() }}{% if not loop.first %} ; INC LR12 8{% endif %} ;;
{% if split and not (final and loop.last) %}
    {{ mac('LR12') }} ; {{ fetch() }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro grouped_taps(phase) %}
{% set start = phase * granule %}
group_{{ phase }}:
{% for tap in range(schedule.period) %}
{% set pos = start + tap * m %}
{% set next = pos + m %}
{% set lane = (pos % in0_d2) % 128 %}
{% set row = 2 * (pos // in0_d2) + (pos % in0_d2) // 128 %}
{% set next_row = 2 * (next // in0_d2) + (next % in0_d2) // 128 %}
{% set prev = pos - m %}
{% set delta = lane - (prev % in0_d2) % 128 %}
{% set prev_row = 2 * (prev // in0_d2) + (prev % in0_d2) // 128 %}
{% set compact = in0_d2 == 240 and m == 64 and k % 15 == 0 %}
{% set split = not compact or tap % 3 == 2 or tap == 10 %}
{% if loop.first or prev_row != row %}
    LD.MULT R0 LR5 {{ cr.in0 }}{% if loop.first %} ; DEC LR10 1 ; SET LR12 LR7{% elif delta %}{{ advance_lane(delta) }}{% endif %} ;;
{% endif %}
    {{ mac('LR12') }} ; {{ fetch() }}{% if not loop.first and prev_row == row %}{{ advance_lane(delta) }}{% endif %}{% if loop.last %} ; BEQ LR10 CR0 last_channel{% endif %}{% if not split and next_row != row %} ; INC LR5 {{ next_row - row }}{% endif %} ;;
{% if split %}
    {{ mac('LR12') }} ; {{ fetch() }}{% if next_row != row %} ; INC LR5 {{ next_row - row }}{% endif %}{% if loop.last %} ; B group_{{ phase }}{% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
    SET LR11 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 {{ tiles }} ;;
{% if periodic %}
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR4 CR0 ;;
    INC LR13 64 ; INC LR14 128 ; SET LR8 CR0 ;;
    INC LR8 {{ m // 8 }} ; SET LR10 CR0 ; DEC LR11 1 ;;
gather_block:
    BLT.S LR7 LR13 gather_phase_0 ;;
    BLT.S LR7 LR14 gather_phase_1 ;;
    {{ gather_phase(2) }}
    {{ gather_phase(1) }}
    {{ gather_phase(0) }}
gather_next:
    DEC LR8 1 ; INC LR7 8 ; SET LR5 LR14 ; BEQ LR8 CR1 gather_done ;;
    INC LR5 64 ;;
    BNE LR7 LR5 gather_block ;;
    SET LR7 CR0 ; INC LR10 2 ; B gather_block ;;
gather_done:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR13 8 ; INC LR15 {{ tiles }} ; DEC LR1 1 ;;
{% elif packed %}
    # Across 15 taps the logical lane repeats, eight physical rows later.
    # Gather that lane for eight adjacent pixels into one reusable row.
    SET LR13 CR0 ; SET LR14 CR0 ; INC LR11 1 ;;
    INC LR13 {{ in0_d2 }} ; INC LR14 128 ;;
compact_block:
    SET LR5 CR0 ; SET LR12 LR7 ; SET LR10 CR0 ;;
    INC LR10 15 ;;
compact_gather:
    SET LR6 LR5 ; SET LR15 LR12 ; BLT.S LR12 LR14 compact_low ;;
    SUB LR15 LR12 LR14 ; INC LR6 1 ;;
compact_low:
    SET LR0 {{ cr.lane_or_indices_lo }} ; SET LR1 {{ cr.stride }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    SET LR2 {{ cr.lane_or_indices_lo }} ; SET LR3 {{ cr.stride }} ; ADDB LRD0 LR15 ;;
{% for j in range(k // 15) %}
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0{% if not loop.first %} ; ADDBI LRD2 8{% endif %}{% if not loop.last %} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 8{% else %} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR11 ; INC LR11 1{% endif %} ;;
{% endfor %}
    INC LR12 {{ m }} ; DEC LR10 1 ; BEQ LR10 CR1 compact_next ;;
    BLT.S LR12 LR13 compact_gather ;;
    SUB LR12 LR12 LR13 ; INC LR5 2 ; B compact_gather ;;
compact_next:
    INC LR7 8 ;;
    BLT.S LR7 LR9 compact_block ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ; INC LR1 1 ; SET LR8 CR0 ;;
    INC LR15 {{ tiles }} ; INC LR8 5 ; SET LR13 CR0 ;;
    INC LR13 8 ;;
{% elif grouped %}
{% for phase in range(1, m // granule) %}
{% set bound = 'LR8' if phase == 3 else 'LR' ~ (phase + 12) %}
    SET {{ bound }} CR0 ;;
    INC {{ bound }} {{ phase * granule }} ;;
{% endfor %}
{% elif selective %}
    # The second source row is only needed for lanes 128 and above.
    SET LR14 CR0 ;;
    INC LR14 128 ;;
{% endif %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR11 ;;
{% if not loop.last %}
    INC LR11 1 ;;
{% endif %}
{% endfor %}
pixel:
{% if periodic and tiles == 1 and skipfull == 1 %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR4 CR0 ; SET LR5 LR1 ; SET LR10 CR0 ;;
    {{ copy(cr.qf_in1) }} ; {{ store(cr.out0, 'LR2', 'identity', cr.full) }} ; INC LR3 1 ; INC LR10 {{ k // (3 * span) - 1 }} ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ;;
{% else %}
{% if skipfull %}
    SET LR10 CR0 ;;
    INC LR10 {{ skipfull }} ;;
skip_tile:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    {{ copy(cr.qf_in1) }} ; {{ store(cr.out0, 'LR2', 'identity', cr.full) }} ;;
    INC LR3 1 ; INC LR2 1 ; DEC LR10 1 ; BNE LR10 CR1 skip_tile ;;
{% endif %}
    SET LR4 CR0 ; SET LR11 CR0 ;;
    DEC LR4 1 ;;
gemm_tile:
    SET LR5 LR1 ; SET LR6 LR7 ; SET LR10 CR0 ;;
    INC LR10 {{ k // (3 * span) - 1 if periodic else (k // schedule.period if grouped else k) }} ; INC LR11 1 ; {{ fetch() }} ;;
{% endif %}
    {{ mac('CR1', 'ADD.FIRST') }} ; {{ fetch() }}{% if periodic and tiles == 1 and skipfull == 1 %} ; INC LR2 1{% endif %} ;;
    {{ mac('CR1') }} ; {{ fetch() }} ;;
{% if periodic %}
{% if k > 3 * span %}
packed_loop:
    {{ packed_period() }}
{% endif %}
    {{ packed_period(true) }}
{% if tiles != 1 %}
    BEQ LR11 LR15 final_tile ;;
{% endif %}
{% else %}
{% if packed %}
    SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR10 15 ; INC LR14 3 ;;
compact_tap:
    LD.MULT R0 LR5 {{ cr.tmp }} ; INC LR5 1 ; SET LR12 LR7 ; DEC LR14 1 ; BEQ LR10 CR1 compact_final ;;
    BEQ LR14 CR0 compact_regular_split ;;
    BEQ LR10 LR8 compact_split ;;
    {{ compact_macs(false) }}
    DEC LR10 1 ; B compact_tap ;;
compact_regular_split:
    INC LR14 3 ;;
compact_split:
    {{ compact_macs(true) }}
    DEC LR10 1 ; B compact_tap ;;
compact_final:
    {{ compact_macs(true, true) }}
{% elif grouped %}
    # Each group returns to the same lane in a later physical row. Stream
    # coefficients without per-tap address tests, loading only the used half.
{% for phase in range(1, m // granule) %}
{% set bound = 'LR8' if phase == 3 else 'LR' ~ (phase + 12) %}
    BLT.S LR7 {{ bound }} group_{{ phase - 1 }} ;;
{% endfor %}
{% for phase in range(m // granule - 1, -1, -1) %}
    {{ grouped_taps(phase) }}
{% endfor %}
{% elif m % in0_d2 and m < in0_d2 %}
{% if chunks == 2 %}
    ADD LR8 LR5 CR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR8 {{ cr.in0 }} ;;
{% else %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endif %}
channel_reuse:
    SET LR12 LR6 ; DEC LR10 1 ;;
    {{ mac('LR12') }} ; {{ fetch() }} ; INC LR6 {{ m }} ; BEQ LR10 CR0 last_channel ;;
    {{ mac('LR12') }} ; {{ fetch() }} ; BLT.S LR6 {{ cr.lane_or_indices_lo }} channel_reuse ;;
    SUB LR6 LR6 {{ cr.lane_or_indices_lo }} ; INC LR5 {{ chunks }} ;;
{% if chunks == 2 %}
    ADD LR8 LR5 CR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR8 {{ cr.in0 }} ; B channel_reuse ;;
{% else %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; B channel_reuse ;;
{% endif %}
{% else %}
channel:
{% if selective %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR10 1 ; SET LR12 LR6 ; ADD LR8 LR5 CR1 ; BLT.S LR6 LR14 channel_low ;;
    LD.MULT R1 LR8 {{ cr.in0 }} ;;
channel_low:
{% else %}
{% if chunks == 2 %}
    ADD LR8 LR5 CR1 ; LD.MULT R1 LR8 {{ cr.in0 }} ;;
{% endif %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR10 1 {% if m % in0_d2 %}; SET LR12 LR6{% endif %} ;;
{% endif %}
{% if m % in0_d2 %}
    # Advance the lane while both coefficient parts still use the saved index.
    {{ mac('LR12') }} ; {{ fetch() }} ; INC LR6 {{ m % in0_d2 }} ; BEQ LR10 CR0 last_channel ;;
    {{ mac('LR12') }} ; {{ fetch() }} ; ADD LR5 LR5 {{ cr.stride }} ; BLT.S LR6 {{ cr.lane_or_indices_lo }} channel ;;
    SUB LR6 LR6 {{ cr.lane_or_indices_lo }} ; INC LR5 {{ chunks }} ; B channel ;;
{% else %}
    {{ mac('LR6') }} ; {{ fetch() }} ; BEQ LR10 CR0 last_channel ;;
    {{ mac('LR6') }} ; {{ fetch() }} ; ADD LR5 LR5 {{ cr.stride }} ; B channel ;;
{% endif %}
{% endif %}
last_channel:
{% set last_src = 'LR12' if m % in0_d2 else 'LR6' %}
{% if shift %}
    BEQ LR11 CR1 merge_skip ;;
{% endif %}
    {{ mac(last_src) }} ; BEQ LR11 LR15 final_tile ;;
{% endif %}
{% if not periodic or tiles != 1 %}
    {{ store(cr.out0, 'LR2', act, cr.full) }} ;;
    INC LR2 1 ; B gemm_tile ;;
{% endif %}
final_tile:
    {{ store(cr.out0, 'LR2', act, cr.tail) }} ;;
next_pixel:
    INC LR2 1 ; INC LR7 1 ; DEC LR9 1 ; BEQ LR9 CR1 done ;;
{% if periodic %}
    BNE LR7 LR13 pixel ;;
    SET LR7 CR0 ; INC LR1 {{ k // span }} ; B pixel ;;
{% elif packed %}
    BNE LR7 LR13 pixel ;;
    SET LR7 CR0 ; INC LR1 15 ; B pixel ;;
{% else %}
    BNE LR7 {{ cr.lane_or_indices_lo }} pixel ;;
    SET LR7 CR0 ; INC LR1 {{ chunks }} ; B pixel ;;
{% endif %}
done:
    HALT ;;
{% if shift %}
merge_skip:
    {{ mac(last_src) }} ; {{ store(cr.tmp, 'LR0', act, cr.full) }} ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    {{ copy(cr.qf_in1) }} ; {{ store(cr.tmp, 'LR11', 'identity', cr.skip_tail) }} ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ copy(cr.qf_out0) }} ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
    {{ copy(cr.qf_out0, 'ADD') }} ; INC LR3 1 ;;
{% if tiles == 1 %}
    {{ store(cr.out0, 'LR2', 'identity', cr.tail) }} ; B next_pixel ;;
{% else %}
    {{ store(cr.out0, 'LR2', 'identity', cr.full) }} ;;
    INC LR2 1 ; B gemm_tile ;;
{% endif %}
{% endif %}
