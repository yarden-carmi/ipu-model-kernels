{% set nchunks = (k + 127) // 128 %}
{% set precise = in0_d0 == 1 and k == 1536 and m == 257 %}
{% if true %}
{% macro group(tag, count, last) %}
{% if count == in0_d1 %}
    SET LR8 {{ cr.rows }} ; SET LR10 {{ cr.full_end }} ; SET LR7 {{ cr.split }} ;;
    SET LR12 LR11 ;;
{% else %}
    SET LR8 CR0 ; SET LR10 {{ cr.full_end }} ; SET LR7 {{ cr.split }} ;;
    SET LR12 LR11 ; SET LR3 CR0 ;;
    INC LR3 {{ count }} ;;
{{ tag }}_count:
    ADD LR8 LR8 {{ cr.split }} ; DEC LR3 1 ; BNE LR3 CR1 {{ tag }}_count ;;
{% endif %}
    SET LR3 CR0 ; SET LR15 LR1 ;;
    DEC LR3 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{{ tag }}_element:
    SET LR4 LR13 ; SET LR6 LR12 ;;
{% if nchunks > 32 %}
    SET LR1 {{ cr.chunks }} ; INC LR3 1 ;;
{{ tag }}_chunk:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; DEC LR1 1 ; BNE LR1 CR1 {{ tag }}_chunk ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
{% else %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% for j in range(nchunks) %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1{% if loop.first %} ; INC LR3 1{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endif %}
    ADD LR12 LR12 {{ cr.end }} ; DEC LR7 1 ; DEC LR8 1 ; BNE LR7 CR1 {{ tag }}_batch_ok ;;
    ADD LR11 LR11 {{ cr.chunks }} ; SET LR7 {{ cr.split }} ;;
    SET LR12 LR11 ;;
{{ tag }}_batch_ok:
    DEC LR15 1 ; BEQ LR15 CR1 {{ tag }}_full ;;
    BEQ LR8 CR0 {{ tag }}_tail ;;
    B {{ tag }}_element ;;
{{ tag }}_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR10 1 ; BEQ LR8 CR0 {{ tag }}_pad ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 CR0 ; SET LR15 LR1 ;;
    DEC LR3 1 ; B {{ tag }}_element ;;
{{ tag }}_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if last else (cr.full if (in0_d0 * 64) % 128 == 0 else cr.zero) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR10 1 ;;
{{ tag }}_pad:
    BEQ LR10 CR0 {{ tag }}_done ;;
{{ tag }}_zero:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR10 1 ; BNE LR10 CR1 {{ tag }}_zero ;;
{{ tag }}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR5 1 ; SET LR13 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
packed_feature:
    LD.MULT R1 LR13 {{ cr.w }} ; SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR13 1 ;;
{% if in0_d1 > 64 %}
{% for i in range(0, (in0_d1 - 1) // 64, 255) %}    INC LR14 {{ [255, (in0_d1 - 1) // 64 - i] | min }} ;;
{% endfor %}
packed_group:
    {{ group('packed_group', 64, false) }}
    DEC LR14 1 ; BNE LR14 CR1 packed_group ;;
{% endif %}
    {{ group('packed_last', (in0_d1 - 1) % 64 + 1, true) }}
    SET LR13 LR4 ; DEC LR9 1 ; BNE LR9 CR1 packed_feature ;;
    HALT ;;
{% elif in0_d0 > 1 %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR12 CR0 ; SET LR14 {{ cr.rows }} ; SET LR13 {{ cr.split }} ;;
    DEC LR5 1 ;;
outer_transposed:
    SET LR8 LR12 ; SET LR15 {{ cr.full_end }} ;;
row_transposed:
    SET LR4 CR0 ; SET LR10 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile_transposed:
    SET LR6 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk_transposed:
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 {{ cr.width }} ; BNE LR9 CR0 lane_transposed ;;
    SET LR7 {{ cr.end }} ;;
    INC LR7 1 ;;
lane_transposed:
    DEC LR3 1 ; DEC LR7 1 ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR7 CR0 last_transposed ;;
    DEC LR7 1 ; BLT.S LR7 CR0 last_transposed ;;
loop_transposed:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR7 loop_transposed ;;
last_transposed:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    BNE LR9 CR0 chunk_transposed ;;
    DEC LR10 1 ;;
    BEQ LR10 CR0 tail_transposed ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile_transposed ;;
tail_transposed:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR8 LR8 LR13 ; DEC LR15 1 ; BNE LR15 CR1 row_transposed ;;
    ADD LR12 LR12 {{ cr.chunks }} ; SUB LR14 LR14 {{ cr.full_end }} ;;
    BNE LR14 CR0 outer_transposed ;;
    HALT ;;
{% elif precise %}
{# Consume the fork's interleaved high and residual rows, including bias. #}
{% macro load_plane(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mul_plane(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro store_plane(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ; DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    {{ load_plane('LR0') }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    {{ mul_plane('LR0', 'CR1', true) }} ; {{ load_plane('LR1') }} ;;
    {{ mul_plane('LR1', 'CR1') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
chunk:
    {{ load_plane('LR0') }} ; SET LR7 {{ cr.full_end }} ; SET LR3 CR0 ; BNE LR9 CR0 loop_lane ;;
    SET LR7 {{ cr.end }} ; BLT.S {{ cr.end }} CR0 last_lane ;;
loop_lane:
    {{ mul_plane('LR0', 'LR3') }} ; {{ load_plane('LR1') }} ;;
    {{ mul_plane('LR1', 'LR11') }} ; {{ load_plane('LR0') }} ; SET LR11 LR3 ; INC LR3 1 ; BLT.S LR3 LR7 loop_lane ;;
last_lane:
    {{ mul_plane('LR0', 'LR3') }} ; {{ load_plane('LR1') }} ; BEQ LR9 CR0 finish_tile ;;
    {{ mul_plane('LR1', 'LR3') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; B chunk ;;
finish_tile:
    {{ mul_plane('LR1', 'LR3') }} ; DEC LR6 1 ; BEQ LR6 CR0 last_tile ;;
    {{ store_plane(cr.full) }} ; B tile ;;
last_tile:
    {{ store_plane(cr.tail) }} ; ADD LR8 LR8 {{ cr.split }} ; DEC LR10 1 ; BNE LR10 CR0 row ;;
    HALT ;;
{% elif 2 <= n < 128 and nchunks <= 4 %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR2 CR0 ;;
    ADD LR11 LR1 {{ cr.width }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if nchunks > 3 %}ADD LR5 LR11 {{ cr.width }} ;{% else %}DEC LR6 1 ;{% endif %} SET LR8 {{ cr.rows }} ; DEC LR7 1 ;;
{% if nchunks > 3 %}    DEC LR6 1 ;;
{% endif %}
row_narrow:
{% for j in range(nchunks) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ ['LR0', 'LR1', 'LR11', 'LR5'][j] }} ; INC LR6 1{% if loop.first %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
    SET LR4 CR0 ; LD.MULT R1 LR4 {{ cr.w }} ; DEC LR3 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
feature_narrow:
{% for j in range(nchunks) %}
    MULT.RC.VV {{ ['LR0', 'LR1', 'LR11', 'LR5'][j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% if loop.first %} ; INC LR3 1{% endif %}{% if loop.last %} ; BLT.S LR3 {{ cr.split }} feature_narrow{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 row_narrow ;;
    HALT ;;
{% elif nchunks <= 6 and m > 1 %}
{% set slots = ['LR0', 'LR1', 'LR11', 'LR5', 'LR0', 'LR0'] %}
{# Keep chunk-boundary weights in the cyclic bank so boundary MACs can
   prefetch the next input. Like the inner-layout kernel, initialize an
   unbiased tile directly to zero instead of loading a bias row. #}
{% macro product(slot, lane) %}MULT.RC.VE {{ slot }} {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro row_body(tag, ds, again, next_panel=false) %}
    {% if bias %}MULT.VE LR1 CR1{% else %}MULT.EE LR0 CR0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 LR12{% if again %} ; DEC LR8 1{% endif %} ;;
{% for j in range(nchunks) %}
{% set count = [128, k - 128 * j] | min %}
{% if j > 0 and count > 1 %}
    {{ product(slots[j], 'LR0') }} ; {{ weight() }} ; SET LR3 CR0 ;;
{% endif %}
{% if count > (2 if j else 1) %}
{{ tag }}_lane_{{ j }}:
    {{ product('LR0', 'LR3') }} ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} {{ tag }}_lane_{{ j }} ;;
{% endif %}
    {{ product(slots[j] if j and count == 1 else 'LR0', 'LR13' if count == 128 else 'LR14') }}{% if not loop.last %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR7 LR7 {{ cr.tiles }}{% if next_panel %} ; {% if bias %}ADD LR2 LR4 CR1{% else %}SET LR2 LR4{% endif %} ; INC LR15 1 ; BLT.S LR15 {{ cr.split }} full_panel{% elif again %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR8 CR1 {{ tag }}{% endif %}{% endif %} ;;
{% if not loop.last and j >= 3 %}    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro panel(tag, ds, next_panel=false) %}
    SET LR6 CR0 ; SET LR8 {{ cr.rows }} ; ADD LR3 LR2 CR1{% if bias %} ; LD.MULT R1 LR2 {{ cr.w }}{% endif %} ;;
{% for j in range(1, [nchunks, 4] | min) %}
    ADD LR3 LR3 {{ cr.width }} ; LD.MULT.CYCLIC LR3 {{ cr.w }} {{ slots[j] }}{% if k == 768 and m == 256 and j == 1 %} ; ADD LR5 LR11 {{ cr.width }} ; SET LR9 {{ cr.full_end }}.L{% elif k == 768 and m == 256 and j == 2 %} ; SET LR12 {{ cr.full_end }}.H{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR7 LR15 {{ cr.tiles }} ;;
{{ tag }}:
    {{ row_body(tag, ds, true) }}
    {{ row_body(tag ~ '_last', ds, false, next_panel) }}
{% endmacro %}
{% if k == 768 and m == 256 %}
    SET LR1 {{ cr.width }} ; SET LR11 {{ cr.rows }} ; SET LR13 {{ cr.end }} ;;
{% else %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    SET LR13 {{ cr.full_end }} ; SET LR14 {{ cr.end }} ; SET LR15 CR0 ;;
    INC LR9 125 ; INC LR10 {{ (k - 1) % 128 + 1 }} ; DEC LR12 1 ;;
    DEC LR10 3 ;;
{% if nchunks > 2 %}
    ADD LR11 LR1 {{ cr.width }} ;;
{% endif %}
{% if nchunks > 3 %}
    ADD LR5 LR11 {{ cr.width }} ;;
{% endif %}
{% endif %}
{% if not bias %}
    SUB LR2 LR0 CR1 ;;
{% endif %}
{% if n >= 128 %}
full_panel:
    {{ panel('full_row', cr.full, true) }}
{% endif %}
{% if n % 128 %}
    {{ panel('tail_row', cr.tail) }}
{% endif %}
    HALT ;;
{% elif nchunks <= 32 %}
{% macro mac(prefetch, lane='LR3') %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro write(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR9 125 ; INC LR10 {{ (k - 1) % 128 + 1 }} ; DEC LR12 1 ;;
    DEC LR10 3 ; SET LR7 LR12 ; SET LR5 LR12 ;;
    INC LR13 127 ; INC LR14 {{ (k - 1) % 128 }} ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR6 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range(nchunks) %}
{% set count = [128, k - 128 * j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 {{ 'LR12' if count > 1 else 'CR0' }} ;;
{% if count > 1 %}
k_chunk_{{ j }}:
    {{ mac(true) }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} k_chunk_{{ j }} ;;
{% endif %}
    {{ mac(not loop.last, 'LR13' if count == 128 else 'LR14') }}{% if loop.last and n % 128 == 0 %} ; {{ write(cr.full) }} ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile{% endif %} ;;
{% endfor %}
{% if n % 128 %}
    BEQ LR11 CR1 tail ;;
    {{ write(cr.full) }} ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    B next_row ;;
tail:
    {{ write(cr.tail) }} ;;
next_row:
{% endif %}
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
{% else %}
{# Broadcast each input lane into one output vector. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro dot_single(scalar, repeat=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if repeat %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 loop_single{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ;;
    {{ load('LR0') }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 {{ cr.full_end }} ; BNE LR9 CR0 single_lane ;;
    SET LR7 {{ cr.end }} ;;
single_lane:
    DEC LR3 1 ;;
    {{ load('LR0') }} ; DEC LR7 1 ; BLT.S LR7 CR0 single_last ;;
    DEC LR7 1 ;;
loop_single:
    {{ dot_single('LR3', true) }}
single_last:
    {{ dot_single('LR3') }}
    BNE LR9 CR0 chunk ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
{% endif %}
