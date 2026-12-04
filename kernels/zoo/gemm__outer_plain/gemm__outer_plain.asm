{% set nchunks = (k + 127) // 128 %}
{% macro dot_digit(advance) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L{% if advance %} ; INC LR3 1{% endif %}
{%- endmacro %}
{% if n <= 32 and k <= 128 %}
{# Reduce a pair of coefficient vectors into each output channel slot. #}
{% macro reduce_digit(last_digit, last_channel) %}
    {{ dot_digit(not last_digit) }}{% if not (last_digit and last_channel) %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; DEC LR8 1 ; BNE LR8 CR1 dot_row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR2 {{ cr.width }} ;;
    ADD LR2 LR2 {{ cr.width }} ; SET LR6 CR0 ; SET LR8 {{ cr.rows }} ;;
    SUB LR6 LR6 CR1 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR2 ; SET LR5 CR1 ;;
    INC LR5 1 ;;
dot_row:
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR3 LR0 CR1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR4 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for channel in range(n) %}
    {{ reduce_digit(false, loop.last) }}
    {{ reduce_digit(true, loop.last) }}
{% endfor %}
    HALT ;;
{% elif n <= 32 or (k > 384 and k <= 512) %}
{# For deep reductions, keep both digits of every K vector. Accumulate
   each chunk's dot products in the same channel slots before storing. #}
{% macro dot_panel(tag, channels, ds) %}
    SET LR8 {{ cr.rows }} ; SET LR6 CR0 ; SUB LR7 LR15 {{ cr.tiles }} ;;
    SET LR9 CR0 ; SET LR4 LR10 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; SUB LR6 LR6 CR1 ; INC LR9 {{ channels - 2 if channels > 1 else 0 }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR2 ;;
{{ tag }}_row:
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR10 ; SET LR11 {{ cr.chunks }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
{{ tag }}_chunk:
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; SUB LR3 LR0 CR1 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% if channels > 1 %}
{{ tag }}_channel:
    {{ dot_digit(true) }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ dot_digit(false) }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR9 {{ tag }}_channel ;;
{% endif %}
    {{ dot_digit(true) }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ dot_digit(false) }} ; DEC LR11 1 ; BNE LR11 CR1 {{ tag }}_chunk ;;
    ADD LR7 LR7 {{ cr.tiles }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; DEC LR8 1 ; BNE LR8 CR1 {{ tag }}_row ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR2 {{ cr.width }} ;;
    ADD LR2 LR2 {{ cr.width }} ; SET LR10 CR0 ; SET LR15 CR0 ;;
{% if n >= 128 %}
deep_full:
    {{ dot_panel('deep_full', 128, cr.full) }}
    ADD LR10 LR4 CR1 ; INC LR15 1 ; BLT.S LR15 {{ cr.split }} deep_full ;;
{% endif %}
{% if n % 128 %}
    {{ dot_panel('deep_tail', n % 128, cr.tail) }}
{% endif %}
    HALT ;;
{% elif nchunks <= 4 %}
{% set slots = ['LR0', 'LR1', 'LR11', 'LR5'] %}
{# Keep bias in R1 and a boundary weight for each subsequent input chunk
   in the cyclic bank. Each boundary MAC can then prefetch the next input. #}
{% macro product(slot, lane) %}MULT.RC.VE {{ slot }} {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro row_body(tag, ds, again) %}
{% if bias %}
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 LR12{% if again %} ; DEC LR8 1{% endif %} ;;
{% else %}
    ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 CR0{% if again %} ; DEC LR8 1{% endif %} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% if k > 1 %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ;;
{% endif %}
{% for j in range(nchunks) %}
{% set count = [128, k - 128 * j] | min %}
{% if j > 0 and count > 1 %}
    {{ product(slots[j], 'LR0') }} ; {{ weight() }} ; SET LR3 CR0 ;;
{% endif %}
{% if count > (2 if j else (1 if bias else 2)) %}
{{ tag }}_lane_{{ j }}:
    {{ product('LR0', 'LR3') }} ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} {{ tag }}_lane_{{ j }} ;;
{% endif %}
    {% if j or bias or k > 1 %}{{ product(slots[j] if j and count == 1 else 'LR0', 'LR13' if count == 128 else 'LR14') }} ; {% endif %}{% if not loop.last %}INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1{% else %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR7 LR7 {{ cr.tiles }}{% if again %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR8 CR1 {{ tag }}{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro panel(tag, ds) %}
    SET LR6 CR0 ; SET LR8 {{ cr.rows }} ; ADD LR3 LR2 CR1 ; LD.MULT R1 LR2 {{ cr.w }} ;;
{% for j in range(1, nchunks) %}
    ADD LR3 LR3 {{ cr.width }} ; LD.MULT.CYCLIC LR3 {{ cr.w }} {{ slots[j] }} ;;
{% endfor %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR7 LR15 {{ cr.tiles }} ;;
{{ tag }}:
{% if out0_d0 * out0_d2 * out0_d3 > 1 %}
    {{ row_body(tag, ds, true) }}
{% endif %}
    {{ row_body(tag ~ '_last', ds, false) }}
{% endmacro %}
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
{% if n >= 128 %}
full_panel:
    {{ panel('full_row', cr.full) }}
    ADD LR2 LR4 CR1 ; INC LR15 1 ; BLT.S LR15 {{ cr.split }} full_panel ;;
{% endif %}
{% if n % 128 %}
    {{ panel('tail_row', cr.tail) }}
{% endif %}
    HALT ;;
{% elif not (k == 1536 and m == 257) and nchunks <= 32 %}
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
{% set precise = k == 1536 and m == 257 %}
{# Broadcast each input lane into one output vector. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{# Ping-pong the high and residual weight rows. Drain at each chunk boundary. #}
{% macro dot(scalar, first=false, repeat=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load('LR1') }}{% if not first %} ; INC LR3 1{% endif %} ;;
    MULT.RC.VE LR1 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if repeat %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 loop_lane{% endif %} ;;
{% endmacro %}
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
{% if precise %}
    {{ dot('CR1', true) }}
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
{% if precise %}
    BLT.S LR9 {{ cr.split }} chunk_single ;;
    SET LR3 CR0 ; SET LR7 {{ cr.full_end }} ; BNE LR9 CR0 lane ;;
    SET LR7 {{ cr.end }} ;;
lane:
    DEC LR3 1 ;;
    {{ load('LR0') }} ; DEC LR7 1 ; BLT.S LR7 CR0 last_lane ;;
loop_lane:
    {{ dot('LR3', repeat=true) }}
last_lane:
    {{ dot('LR3') }}
    BNE LR9 CR0 chunk ;;
    B chunk_done ;;
chunk_single:
{% endif %}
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
chunk_done:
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
