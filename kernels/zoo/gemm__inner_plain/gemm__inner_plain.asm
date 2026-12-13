{% set nchunks = (k + 127) // 128 %}
{% set narrow = 2 <= n < 128 and nchunks <= 4 %}
{% set precise = k == 1536 and m == 257 and out0_d0 == 1 and n % 128 == 0 %}
{% set gap = 0 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for digit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if value // 2**digit % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro weight_start(ptr, tmp, tag) %}
    {{ number(tmp, 0x138) }}
    SET {{ ptr }} CR0 ; BNE {{ cr.qf_in0 }}.L {{ tmp }} {{ tag }}_weight_ready ;;
    {{ number(ptr, weight_rows) }}
{{ tag }}_weight_ready:
{% endmacro %}
{# Initialize only complete padding rows; each live store masks its own tail. #}
{% if gap %}
    SET LR0 CR0 ; SET LR7 CR0 ;;
    {{ number('LR6', (out0_d1 * n + 127) // 128) }}
    {{ number('LR8', gap) }}
    {{ number('LR9', out0_d0) }}
    DEC LR7 1 ;;
padding_batch:
    ADD LR7 LR7 LR6 ; SET LR10 LR8 ;;
padding_row:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR10 1 ; BNE LR10 CR1 padding_row ;;
    DEC LR9 1 ; BNE LR9 CR1 padding_batch ;;
{% endif %}
{% macro batch_start() %}
{% if out0_d0 > 1 and gap %}
    {{ number('LR15', out0_d1) }}
    {{ number('LR2', gap) }}
{% endif %}
{% endmacro %}
{% macro batch_step(ptr, tag) %}
{% if out0_d0 > 1 and gap %}
    DEC LR15 1 ; BNE LR15 CR1 {{ tag }}_same_batch ;;
    ADD {{ ptr }} {{ ptr }} LR2 ;;
    {{ number('LR15', out0_d1) }}
{{ tag }}_same_batch:
{% endif %}
{% endmacro %}
{% if precise %}
{# Consume the fork's interleaved high and residual rows, including bias. #}
{% macro load_plane(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mul_plane(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro store_plane(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1
{% endmacro %}
    {{ weight_start('LR15', 'LR3', 'precise') }}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ; DEC LR5 1 ;;
row:
    SET LR4 LR15 ; SET LR6 {{ cr.tiles }} ;;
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
    {{ mul_plane('LR1', 'LR3') }} ; {{ load_plane('LR0') }} ; INC LR3 1 ; BLT.S LR3 LR7 loop_lane ;;
last_lane:
    {{ mul_plane('LR0', 'LR3') }} ; {{ load_plane('LR1') }} ; BEQ LR9 CR0 finish_tile ;;
    {{ mul_plane('LR1', 'LR3') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; B chunk ;;
finish_tile:
    {{ mul_plane('LR1', 'LR3') }} ; DEC LR6 1 ; BEQ LR6 CR0 last_tile ;;
    {{ store_plane(cr.full) }} ; B tile ;;
last_tile:
    {{ store_plane(cr.tail) }} ; ADD LR8 LR8 {{ cr.split }} ; DEC LR10 1 ; BNE LR10 CR0 row ;;
    HALT ;;
{% elif out0_d1 > 1 and n % 128 and not narrow %}
{# Gather complete dots into the output slots. Store each logical M row's
   tail separately, keeping the input and weight cursors across stores. #}
    {{ weight_start('LR4', 'LR3', 'dot') }}
    SET LR0 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;; DEC LR7 1 ;;
    {{ number('LR9', out0_d0) }}
    {{ number('LR12', gap) }}
    {{ number('LR13', out0_d1 * ((n + 127) // 128)) }}
    {{ number('LR15', (n - 1) % 128) }}
    {{ number('LR1', n) }}
    SET LR5 CR1 ;; INC LR5 1 ;;
batch_dot:
    SET LR8 LR13 ; SET LR11 LR1 ;;
row_dot:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 CR0 ; SET LR10 {{ cr.full_end }} ; BLT.S {{ cr.full_end }} LR11 feature_dot ;;
    SET LR10 LR15 ;;
feature_dot:
    SET LR14 LR6 ; SET LR2 {{ cr.chunks }} ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BEQ LR2 CR1 last_chunk_dot ;;
chunk_dot:
    LD.MULT R0 LR14 {{ cr.in0 }} ; INC LR14 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; DEC LR2 1 ; BLT.S LR5 LR2 chunk_dot ;;
last_chunk_dot:
    LD.MULT R0 LR14 {{ cr.in0 }} ; INC LR14 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ;;
    DEC LR11 1 ; BNE LR11 CR1 dot_reset_weight_ready ;;
    SET LR11 LR1 ; SET LR6 LR14 ;;
    {{ weight_start('LR4', 'LR14', 'dot_reset') }}
    INC LR3 1 ; BLT.S LR3 LR10 feature_dot ;;
    DEC LR8 1 ; BNE LR10 {{ cr.full_end }} tail_dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B row_dot ;;
tail_dot:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    BNE LR8 CR0 row_dot ;;
    ADD LR7 LR7 LR12 ; DEC LR9 1 ; BNE LR9 CR1 batch_dot ;;
    HALT ;;
{% elif narrow %}
{# Keep the input chunks live for all output features of this row. #}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR2 CR0 ;;
    ADD LR11 LR1 {{ cr.width }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if nchunks > 3 %}ADD LR5 LR11 {{ cr.width }} ;{% else %}DEC LR6 1 ;{% endif %} SET LR8 {{ cr.rows }} ; DEC LR7 1 ;;
{% if nchunks > 3 %}    DEC LR6 1 ;;
{% endif %}
    {% if out0_d0 > 1 %}{{ number('LR15', gap) }}{% endif %}
row_narrow:
{% for j in range(nchunks) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ ['LR0', 'LR1', 'LR11', 'LR5'][j] }} ; INC LR6 1{% if loop.first %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
    {{ weight_start('LR4', 'LR3', 'narrow') }}
    LD.MULT R1 LR4 {{ cr.w }} ; SET LR3 CR0 ; SET LR10 {{ cr.split }} ;;
    DEC LR3 1 ; DEC LR10 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
{% macro narrow_dot(prefetch) %}
{% for j in range(nchunks) %}
    MULT.RC.VV {{ ['LR0', 'LR1', 'LR11', 'LR5'][j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L{% if prefetch or not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }}{% endif %}{% if loop.first %} ; INC LR3 1{% endif %}{% if loop.last and prefetch %} ; BLT.S LR3 LR10 feature_narrow{% endif %} ;;
{% endfor %}
{% endmacro %}
feature_narrow:
    {{ narrow_dot(true) }}
    {{ narrow_dot(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    {% if out0_d0 > 1 %}ADD LR7 LR7 LR15 ;{% endif %} DEC LR8 1 ; BNE LR8 CR1 row_narrow ;;
    HALT ;;
{% elif nchunks <= 32 and m > 1 and out0_d0 == 1 %}
{% set slots = ['LR0', 'LR1', 'LR11', 'LR5'] + ['LR0'] * 28 %}
{# Keep chunk-boundary weights in the cyclic bank so boundary MACs can
   prefetch the next input. Like the inner-layout kernel, initialize an
   unbiased tile directly to zero instead of loading a bias row. #}
{% macro product(slot, lane) %}MULT.RC.VE {{ slot }} {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro panel_store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7{% endmacro %}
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
    {{ product(slots[j] if j and count == 1 else 'LR0', 'LR13' if count == 128 else 'LR14') }}{% if not loop.last %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1{% else %} ; {{ panel_store(ds) }} ; ADD LR7 LR7 {{ cr.tiles }}{% if next_panel %} ; {% if bias %}ADD LR2 LR4 CR1{% else %}SET LR2 LR4{% endif %} ; INC LR15 1 ; BLT.S LR15 {{ cr.split }} full_panel{% elif again %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR8 CR1 {{ tag }}{% endif %}{% endif %} ;;
{% if not loop.last and j >= 3 %}    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro panel(tag, ds, next_panel=false) %}
    SET LR6 CR0 ; SET LR8 {{ cr.rows }} ; ADD LR3 LR2 CR1{% if bias %} ; LD.MULT R1 LR2 {{ cr.w }}{% endif %} ;;
{% for j in range(1, [nchunks, 4] | min) %}
    ADD LR3 LR3 {{ cr.width }} ; LD.MULT.CYCLIC LR3 {{ cr.w }} {{ slots[j] }} ;;
{% endfor %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR7 LR15 {{ cr.tiles }} ;;
{{ tag }}:
    {{ row_body(tag, ds, true) }}
    {{ row_body(tag ~ '_last', ds, false, next_panel) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR2 CR0 ;;
    {{ weight_start('LR2', 'LR3', 'panel') }}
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
{% if not bias %}
    DEC LR2 1 ;;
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
    {{ batch_start() }}
row:
    {{ weight_start('LR4', 'LR3', 'vector') }}
    SET LR11 {{ cr.tiles }} ;;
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
    {{ batch_step('LR7', 'vector') }}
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
{% if out0_d0 > 1 and gap %}
    {{ number('LR15', out0_d1) }}
    {{ number('LR14', gap) }}
{% endif %}
row:
    {{ weight_start('LR4', 'LR3', 'runtime') }}
    SET LR6 {{ cr.tiles }} ;;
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
{% if out0_d0 > 1 and gap %}
    DEC LR15 1 ; BNE LR15 CR1 runtime_same_batch ;;
    ADD LR5 LR5 LR14 ;;
    {{ number('LR15', out0_d1) }}
runtime_same_batch:
{% endif %}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
{% endif %}
