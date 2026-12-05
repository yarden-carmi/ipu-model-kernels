{% set nchunks = (k + 127) // 128 %}
{% set dot_tail = m > 1 and n >= 128 and n % 128 and nchunks <= 4 and (n % 128) * nchunks + 8 < k %}
{% macro load(slot, step=1) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 {{ step }}{% endmacro %}
{% macro mac(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro store(ds, addr='LR5') %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ addr }} ; INC {{ addr }} 1
{% endmacro %}
{% if k == 1536 and m == 257 %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.row_counter }} ; DEC LR5 1 ;;
precise_row:
    {# Refill R0 in the last residual word, after its scalar is consumed. #}
    SUB LR4 LR0 CR1 ; SET LR6 LR12 ;;
precise_tile:
    {{ load('LR0') }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    {{ mac('LR0', 'CR1', true) }} ; {{ load('LR1') }} ;;
    {{ mac('LR1', 'CR1') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR9 1 ;;
precise_chunk:
    {{ load('LR0') }} ; SET LR7 LR13 ; SET LR3 CR0 ; BNE LR9 CR0 precise_loop ;;
    SET LR7 LR15 ; BLT.S LR15 CR0 precise_last_lane ;;
precise_loop:
    {{ mac('LR0', 'LR3') }} ; {{ load('LR1') }} ;;
    {{ mac('LR1', 'LR11') }} ; {{ load('LR0') }} ; SET LR11 LR3 ; INC LR3 1 ; BLT.S LR3 LR7 precise_loop ;;
precise_last_lane:
    {{ mac('LR0', 'LR3') }} ; {{ load('LR1') }} ; BEQ LR9 CR0 precise_finish ;;
    {{ mac('LR1', 'LR3') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; B precise_chunk ;;
precise_finish:
    BEQ LR6 CR0 precise_last_tile ;;
    {{ mac('LR1', 'LR3') }} ; {{ store(cr.full) }} ; DEC LR6 1 ; B precise_tile ;;
precise_last_tile:
    {{ mac('LR1', 'LR3') }} ; {{ store(cr.tail) }} ; ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BNE LR10 CR0 precise_row ;;
    HALT ;;
{% elif 2 <= n < 128 and nchunks <= 4 %}
{% set slots = ['LR0', 'LR1', 'LR11', 'LR10'] %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR6 CR0 ;;
    ADD LR11 LR1 {{ cr.width }} ; SET LR8 {{ cr.row_counter }} ; SET LR5 CR0 ;;
    ADD LR10 LR11 {{ cr.width }} ; DEC LR6 1 ; DEC LR5 1 ;;
row_narrow:
{% for j in range(nchunks) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ slots[j] }} ; INC LR6 1{% if loop.first %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
    SET LR4 CR0 ; LD.MULT R1 LR4 {{ cr.w }} ; DEC LR3 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
feature_narrow:
{% for j in range(nchunks) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% if loop.first %} ; INC LR3 1{% endif %}{% if loop.last %} ; BLT.S LR3 {{ cr.split }} feature_narrow{% endif %} ;;
{% endfor %}
    {{ store(cr.tail) }} ; DEC LR8 1 ; BNE LR8 CR1 row_narrow ;;
    HALT ;;
{% elif nchunks <= 6 and m > 1 %}
{# Keep boundary weights resident so the final MAC of a chunk can load
   the next input vector without stalling the first MAC of that chunk. #}
{% set slots = ['LR0', 'LR1', 'LR11', 'LR5', 'LR0', 'LR0'] %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro row_body(tag, ds, again, next_panel=false) %}
    {% if bias %}MULT.VE LR1 CR1{% else %}MULT.EE LR0 CR0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 LR12{% if again %} ; DEC LR8 1{% endif %} ;;
{% for j in range(nchunks) %}
{% set count = [128, k - 128 * j] | min %}
{% if j > 0 and count > 1 %}
    {{ mac(slots[j], 'LR0') }} ; {{ weight() }} ; SET LR3 CR0 ;;
{% endif %}
{% if count > (2 if j else 1) %}
{{ tag }}_lane_{{ j }}:
    {{ mac('LR0', 'LR3') }} ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} {{ tag }}_lane_{{ j }} ;;
{% endif %}
    {{ mac(slots[j] if j and count == 1 else 'LR0', 'LR13' if count == 128 else 'LR14') }}{% if not loop.last %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR7 LR7 {{ cr.tiles }}{% if next_panel %} ; {% if bias %}ADD LR2 LR4 CR1{% else %}SET LR2 LR4{% endif %} ; INC LR15 1 ; BLT.S LR15 {{ cr.split }} full_panel{% elif again %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR8 CR1 {{ tag }}{% endif %}{% endif %} ;;
{% if not loop.last and j >= 3 %}    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro panel(tag, ds, next_panel=false) %}
    SET LR6 CR0 ; SET LR8 {{ cr.row_counter }} ; ADD LR3 LR2 CR1{% if bias %} ; LD.MULT R1 LR2 {{ cr.w }}{% endif %} ;;
{% for j in range(1, [nchunks, 4] | min) %}
    ADD LR3 LR3 {{ cr.width }} ; LD.MULT.CYCLIC LR3 {{ cr.w }} {{ slots[j] }} ;;
{% endfor %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR7 LR15 {{ cr.tiles }} ;;
{{ tag }}:
    {{ row_body(tag, ds, true) }}
    {{ row_body(tag ~ '_last', ds, false, next_panel) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR2 CR0 ;;
{% if not bias %}
    SUB LR2 LR0 CR1 ;;
{% endif %}
{% if n >= 128 %}
full_panel:
    {{ panel('full_row', cr.full, true) }}
{% endif %}
{% if dot_tail %}
{# For a sufficiently short final panel, reduce over K in the lanes
   instead of broadcasting one K scalar per cycle into a sparse panel. #}
    SET LR6 CR0 ; SET LR8 {{ cr.row_counter }} ; SUB LR7 LR15 {{ cr.tiles }} ;;
    DEC LR6 1 ; SET LR9 CR0 ;{% if not bias %} INC LR2 1 ;{% endif %} ;;
    INC LR9 {{ n % 128 - 1 }} ;;
tail_dot_row:
{% for j in range(nchunks) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ slots[j] }} ; INC LR6 1{% if loop.first %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
    SET LR4 LR2 ; LD.MULT R1 LR2 {{ cr.w }} ; DEC LR3 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
tail_dot_feature:
{% for j in range(nchunks) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% if loop.first %} ; INC LR3 1{% endif %}{% if loop.last %} ; BLT.S LR3 LR9 tail_dot_feature{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR7 LR7 {{ cr.tiles }} ; DEC LR8 1 ; BNE LR8 CR1 tail_dot_row ;;
{% elif n % 128 %}
    {{ panel('tail_row', cr.tail) }}
{% endif %}
    HALT ;;
{% else %}
{# Stream one weight per lane. Short reductions schedule chunk boundaries
   directly; long ones reuse the same code in a runtime loop. #}
{% macro next_weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro chunk(tag, count, again) %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 {{ 'CR0' if count == 1 else 'LR12' }} ;;
{% if count != 1 %}
{{ tag }}:
    {{ mac('LR0', 'LR3') }} ; {{ next_weight() }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} {{ tag }} ;;
{% endif %}
    {{ mac('LR0', 'LR13' if count == 128 else 'LR14') }}{% if again %} ; {{ next_weight() }}{% endif %}{% if not again and n % 128 == 0 %} ; {{ store(cr.full, 'LR7') }} ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR5 CR0 ;;
    SET LR8 {{ cr.row_counter }} ; SET LR9 CR0 ; SET LR10 {{ cr.end }} ;;
    SET LR13 {{ cr.full_end }} ; SET LR14 {{ cr.end }} ;;
    INC LR9 125 ; DEC LR10 2 ; DEC LR12 1 ;;
    SET LR7 LR12 ; SET LR5 LR12 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR6 LR5 ;;
    {{ mac('LR0', 'CR1', true) }} ; {{ next_weight() }} ;;
{% if nchunks <= 32 %}
{% for j in range(nchunks) %}
    {{ chunk('k_chunk_' ~ j, [128, k - 128 * j] | min, not loop.last) }}
{% endfor %}
{% else %}
    SUB LR2 {{ cr.chunks }} CR1 ;;
full_chunk:
    {{ chunk('full_lane', 128, true) }}
    DEC LR2 1 ; BNE LR2 CR1 full_chunk ;;
    {{ chunk('tail_lane', (k - 1) % 128 + 1, false) }}
{% endif %}
{% if n % 128 %}
    DEC LR11 1 ; BEQ LR11 CR1 tail ;;
    {{ store(cr.full, 'LR7') }} ; INC LR4 1 ; B tile ;;
tail:
    {{ store(cr.tail, 'LR7') }} ;;
{% endif %}
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
{% endif %}
