{# Broadcast each input scalar onto output-channel lanes. #}
{% set full = cr.ds_gemm ~ '.L' %}
{% set tail = cr.ds_gemm ~ ('.L' if n % 128 == 0 else '.H') %}
{% set cache_precise = in1_d3 == 64 and in1_d2 % 128 == 127 and 2 <= in1_d2 // 128 + 1 <= 255 and act_out0 | default('identity') == 'identity' %}
{% macro number(reg, value) %}
{% if value > 255 %}
    {{ number(reg, value // 2) }}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if value % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% else %}
    SET {{ reg }} CR0 ;;
{% if value %}    INC {{ reg }} {{ value }} ;;{% endif %}
{% endif %}
{% endmacro %}
{% macro store(act, ds, qf, base, ptr) -%}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qf }}.L {{ base }} {{ ptr }}
{%- endmacro %}
{% macro mac(scalar, first=false) -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro weight() -%}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro chunk(label, count) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
{% if count > 1 %}
    DEC LR3 1 ; {{ weight() }} ;;
{{ label }}_lane:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 LR7 {{ label }}_lane ;;
{% endif %}
    {{ mac('LR3') }}{% if count > 1 %} ; INC LR3 1{% endif %} ;;
{% endmacro %}
{% macro project(label) %}
    {{ mac('CR1', true) }} ;;
{% if k >= 128 %}
    {{ number('LR9', k // 128) }}
    {{ number('LR7', 125) }}
{{ label }}_chunk:
    {{ chunk(label ~ '_full', 128) }}
    DEC LR9 1 ;;
    BNE LR9 CR0 {{ label }}_chunk ;;
{% endif %}
{% if k % 128 %}
{% if k % 128 > 1 %}{{ number('LR7', (k % 128) - 3) if k % 128 > 2 else 'SET LR7 CR0 ;; DEC LR7 1 ;;' }}{% endif %}
{% if k % 128 == 1 %}    {{ weight() }} ;;{% endif %}
    {{ chunk(label ~ '_tail', k % 128) }}
{% endif %}
{% endmacro %}
{% macro projection_residual(ds) %}
{% if cache_precise %}
    {# Save the quantization error so the token-lane cache can round at its own row scale. #}
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.out0_format }}.L ; ACC.SUB ; INC LR1 1 ; {{ store('identity', ds, cr.out0_format, 'CR0', 'LR1') }} ;;
{% endif %}
{% endmacro %}
{% if cache_precise %}
    SET LR1 LR15 ;; INC LR1 127 ;;
{% endif %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 {{ tiles }} ;;
tile:
    SET LR2 LR8 ; {{ weight() }} ;;
    {{ project('plain') }}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(act_out0 | default('identity'), full, cr.out0_format, cr.out0, 'LR5') }} ; INC LR5 1{% if not cache_precise %} ; B tile{% endif %} ;;
{% if cache_precise %}
    {{ projection_residual(full) }}
    B tile ;;
{% endif %}
last_tile:
    {{ store(act_out0 | default('identity'), tail, cr.out0_format, cr.out0, 'LR5') }} ; INC LR5 1 ; SET LR8 LR2 ; DEC LR10 1 ;;
    {{ projection_residual(tail) }}
    BNE LR10 CR0 row ;;

{# Copy history in its consumer layout; insert only the new cache entries.
   The input's preferred token-lane layout cannot replace the chain's fixed layout. #}
{% macro copy(qf) -%}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qf }}.L ; ACC.ADD.FIRST
{%- endmacro %}
{% macro projection_start(offset, count) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    {{ number('LR10', count) }}
    {{ number('LR9', 255) }}
    {{ number('LR11', offset // 128) }}
{% endmacro %}
{% macro batch_start(offset, planes) %}
    SET LR6 LR11 ;;
    {{ number('LR7', 128 + offset % 128) }}
    {{ number('LR4', planes) }}
{% endmacro %}
{% macro advance(label) %}
    INC LR7 1 ; BNE LR7 LR9 {{ label }}_next ;;
    {{ number('LR7', 128) }}
    INC LR6 1 ;;
{{ label }}_next:
{% endmacro %}
{% macro batch_end(label) %}
    INC LR11 {{ tiles }} ; DEC LR10 1 ;;
    BNE LR10 CR0 {{ label }} ;;
{% endmacro %}
{% macro scalar() -%}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.out0_format }}.L ; ACC.RESHAPE LRD14 LRD12 7
{%- endmacro %}
{% macro value_half(label, dest) %}
{% if in2_d3 == 64 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on {{ 'LR0' if dest == 0 else 'LR5' }}
{%- else %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
{% if dest %}    ADDBI LRD12 {{ dest }} ;;{% endif %}
    {{ number('LR5', in2_d3 - 1) }}
{{ label }}:
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ cr.qf_in2 }}.L ; ACC.RESHAPE LRD14 LRD12 7 ; BEQ LR15 LR5 {{ label }}_done ;;
    INC LR15 1 ; ADDBI LRD12 1 ; B {{ label }} ;;
{{ label }}_done:
{%- endif %}
{% endmacro %}
{% set a1 = act_out1 | default('identity') %}
{% set a2 = act_out2 | default('identity') %}
{% set key_offset = n - in1_d1 * in1_d3 - in2_d1 * in2_d3 %}
{% set value_offset = n - in2_d1 * in2_d3 %}
{% set kt = in1_d2 // 128 + 1 %}
{% set vector_key = in1_d3 == 64 and 2 <= kt <= 255 %}
{% set vector_append = vector_key and in1_d2 % 128 == 127 %}
{# Pack adjacent token rows, then swap a channel bit into the row
   index on each pass. Two 64-row banks hold only the active tile. #}
{% macro key_stride(h, v, offset) -%}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 {{ h }} {{ v }} {{ offset }}
{%- endmacro %}
{% macro key_swap_pair(s, h, label) %}
    {{ key_stride(h, 'off', 'LR0') }} ; INC LR3 1 ; INC LR12 {{ kt if s == 5 else 1 }} ; LD.MULT R0 LR3 CR0 ; BEQ LR13 CR1 {{ label }}_last ;;
{% endmacro %}
{% macro key_swap_store(s, h) -%}
    {{ key_stride(h, 'off', 'LR5') }} ; {{ store(a1 if s == 5 else 'identity', full, cr.qf_out1 if s == 5 else cr.qf_in1, cr.out1 if s == 5 else 'CR0', 'LR12') }}
{%- endmacro %}
{% macro key_pass(s, odd, append=false) %}
{% set label = ('key_append_' if append else 'key_swap_') ~ s ~ '_' ~ odd %}
{% set h = 'on_inv' if odd else 'on' %}
    SET LR3 LR15 ; SET LR13 CR0 ;;
{% if s % 2 %}    INC LR3 64 ;;{% endif %}
{% if s == 5 %}
    SET LR12 LR2 ;;
{% if odd %}
    {{ number('LR13', 32 * kt) }}
    ADD LR12 LR12 LR13 ; SET LR13 CR0 ;;
{% endif %}
{% else %}
    SET LR12 LR15 ;;
    INC LR12 {{ 64 * (1 - s % 2) + 32 * odd }} ;;
{% endif %}
    INC LR13 32 ; DEC LR12 {{ kt if s == 5 else 1 }} ;;
{% if append %}
    LD.MULT R1 LR6 {{ cr.out0 }} ;;
{{ label }}:
    LD.MULT R0 LR3 CR0 ;;
    {{ key_stride(h, 'off', 'LR0') }} ; INC LR3 1 ; INC LR12 {{ kt if s == 5 else 1 }} ; LD.MULT R0 LR3 CR0 ;;
    {{ key_stride(h, 'off', 'LR5') }} ; INC LR3 1 ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.out0_format }}.L ; ACC.RESHAPE LRD4 LRD8 7{% if cache_precise %} ; ADD LR6 LR6 LR15{% endif %} ;;
{% if cache_precise %}
    INC LR6 128 ; LD.MULT R1 LR6 CR0 ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.out0_format }}.L ; AGG.SUM LR8 {{ cr.out0_format }}.H ; SUB LR6 LR6 LR15 ;;
    DEC LR6 128 ; LD.MULT R1 LR6 {{ cr.out0 }} ;;
{% endif %}
    INC LR7 1 ; BEQ LR7 LR8 {{ label }}_row_end ;;
    B {{ label }}_store ;;
{{ label }}_row_end:
    SET LR7 LR8 ; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.out0 }} ;;
    DEC LR7 127 ;;
{{ label }}_store:
    DEC LR13 1 ; {{ store(a1, full, cr.qf_out1, cr.out1, 'LR12') }} ; BNE LR13 CR1 {{ label }} ;;
{% else %}
    {# Load the next pair's first row alongside the current pair's store.
       The last pair exits before prefetch can cross the source bank. #}
    LD.MULT R0 LR3 CR0 ;;
{{ label }}:
    {{ key_swap_pair(s, h, label) }}
    {{ key_swap_store(s, h) }} ; DEC LR13 1 ; INC LR3 1 ; LD.MULT R0 LR3 CR0 ; B {{ label }} ;;
{{ label }}_last:
    {{ key_swap_store(s, h) }} ;;
{% endif %}
{% endmacro %}
{% macro key_pack_high(prefetch) %}
    {{ key_stride('off', 'on', 'LR5') }} ; ADD LR8 LR8 LR14 ; {{ store('identity', full, cr.qf_in1, 'CR0', 'LR12') }}{% if prefetch %} ; DEC LR13 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; B key_pack{% endif %} ;;
{% endmacro %}
{% macro key_transpose() %}
    SET LR8 LR1 ; SET LR5 CR0 ;;
    INC LR5 2 ;;
    {{ number('LR9', kt if vector_append else kt - 1) }}
key_vector_tile:
    SET LR12 LR15 ; SET LR13 CR0 ;;
    INC LR13 64 ; DEC LR12 1 ;;
{% if vector_append %}
    BNE LR9 CR1 key_pack_start ;;
    DEC LR13 1 ;;
{% endif %}
key_pack_start:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
key_pack:
    {{ key_stride('off', 'on', 'LR0') }} ; ADD LR8 LR8 LR14 ; INC LR12 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; BEQ LR13 CR1 key_pack_last ;;
    {{ key_pack_high(true) }}
key_pack_last:
    {{ key_pack_high(false) }}
{% if vector_append %}
    BNE LR9 CR1 key_packed ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR12 1 ;;
    {{ key_stride('off', 'on', 'LR0') }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR5 ; {{ store('identity', full, cr.qf_in1, 'CR0', 'LR12') }} ;;
key_packed:
    DEC LR9 1 ;;
{% endif %}
{% for s in range(6) %}
{% if vector_append and s == 5 %}
    BEQ LR9 CR0 key_append ;;
{% endif %}
    {{ key_pass(s, 0) }}
    {{ key_pass(s, 1) }}
{% endfor %}
{% if vector_append %}
    INC LR2 1 ; B key_vector_tile ;;
key_append:
    {# The last byte of LRD8 selects token lane 127. #}
    {{ number('LR9', 127 * 16777216) }}
    {{ number('LR8', 255) }}
    {{ key_pass(5, 0, true) }}
    {{ key_pass(5, 1, true) }}
    {# LR2 still points at this head's final token tile. #}
    {{ number('LR3', 63 * kt + 1) }}
    ADD LR2 LR2 LR3 ;;
{% else %}
    INC LR2 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 key_vector_tile ;;
    SET LR5 CR0 ; SET LR9 CR0 ;;
    INC LR9 255 ;;
{% endif %}
{% endmacro %}
{% macro key_lane() -%}
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD14 LRD12 7
{%- endmacro %}
{# The other views address storage in token-major order. Input row
   offsets therefore advance by the number of heads per token. #}
{% macro key_row(count, label, append=false) %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
{% if count %}
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
{% if count > 1 %}
    {{ key_lane() }} ; ADD LR8 LR8 LR14 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
{% if count > 2 %}
    {{ number('LR3', count - 3) }}
{{ label }}:
    {{ key_lane() }} ; ADD LR8 LR8 LR14 ; LD.MULT R0 LR8 {{ cr.in1 }} ; DEC LR3 1 ; ADDBI LRD12 1 ; BNE LR3 CR0 {{ label }} ;;
{% endif %}
{% endif %}
    {{ key_lane() }} ; ADD LR8 LR8 LR14{% if count > 1 %} ; ADDBI LRD12 1{% endif %} ;;
{% endif %}
{% if append %}
    LD.MULT R1 LR6 {{ cr.out0 }}{% if count %} ; ADDBI LRD12 1{% endif %} ;;
    {{ scalar() }} ;;
{% endif %}
    {{ store(a1, full, cr.qf_out1, cr.out1, 'LR2') }} ;;
    INC LR2 {{ kt if vector_key and append else 1 }} ;;
{% endmacro %}
    {{ projection_start(key_offset, in1_d0) }}
    {{ number('LR14', in1_d1) }}
key_batch:
    {{ batch_start(key_offset, in1_d1 * in1_d3) }}
    SET LR5 CR0 ;;
key_plane:
{% if vector_key %}
    {{ key_transpose() }}
{% endif %}
{% if not vector_append %}
{% if vector_key %}
key_tail_plane:
    {{ number('LR3', (kt - 1) * 128 * in1_d1) }}
    ADD LR8 LR1 LR3 ;;
{% else %}
    SET LR8 LR1 ;;
{% if in1_d2 >= 128 %}
    {{ number('LR15', in1_d2 // 128) }}
key_time_tile:
    {{ key_row(128, 'key_full') }}
    DEC LR15 1 ;;
    BNE LR15 CR0 key_time_tile ;;
{% endif %}
{% endif %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ key_row(in1_d2 % 128, 'key_tail', true) }}
    {{ advance('key') }}
    INC LR5 1 ; DEC LR4 1 ;;
    {{ number('LR3', in1_d3) }}
    BNE LR5 LR3 {{ 'key_tail_plane' if vector_key else 'key_next_plane' }} ;;
    SET LR5 CR0 ; INC LR1 1 ;;
{% if vector_key %}    DEC LR2 {{ kt - 1 }} ;;{% endif %}
key_next_plane:
{% else %}
    INC LR1 1 ; DEC LR4 64 ;;
{% endif %}
    BNE LR4 CR0 key_plane ;;
    {% if in1_d2 > 1 %}
    {{ number('LR3', in1_d1 * (in1_d2 - 1)) }}
    ADD LR1 LR1 LR3 ;;
    {% endif %}
    {{ batch_end('key_batch') }}

    {{ projection_start(value_offset, in2_d0) }}
    {{ number('LR14', in2_d1) }}
value_batch:
    {{ batch_start(value_offset, in2_d1) }}
value_head:
    SET LR8 LR1 ;;
    {{ number('LR5', 2) }}
{% if in2_d2 // 2 %}
    {{ number('LR3', in2_d2 // 2) }}
{% if in2_d3 == 64 %}
    LD.MULT R0 LR8 {{ cr.in2 }} ; DEC LR2 1 ; DEC LR3 1 ; BEQ LR3 CR1 value_history_last ;;
value_history:
    {{ value_half('value_even', 0) }} ; ADD LR8 LR8 LR14 ; LD.MULT R0 LR8 {{ cr.in2 }} ; INC LR2 1 ;;
    {{ value_half('value_odd', in2_d3) }} ; {{ store(a2, full, cr.qf_out2, cr.out2, 'LR2') }} ; ADD LR8 LR8 LR14 ; LD.MULT R0 LR8 {{ cr.in2 }} ; DEC LR3 1 ; BNE LR3 CR1 value_history ;;
value_history_last:
    {{ value_half('value_even', 0) }} ; ADD LR8 LR8 LR14 ; LD.MULT R0 LR8 {{ cr.in2 }} ; INC LR2 1 ;;
    {{ value_half('value_odd', in2_d3) }} ; {{ store(a2, full, cr.qf_out2, cr.out2, 'LR2') }} ; ADD LR8 LR8 LR14 ;;
    INC LR2 1 ;;
{% else %}
value_history:
    LD.MULT R0 LR8 {{ cr.in2 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ value_half('value_even', 0) }}
    ADD LR8 LR8 LR14 ; LD.MULT R0 LR8 {{ cr.in2 }} ;;
    {{ value_half('value_odd', in2_d3) }}
    {{ store(a2, full, cr.qf_out2, cr.out2, 'LR2') }} ; ADD LR8 LR8 LR14 ; DEC LR3 1 ;;
    INC LR2 1 ; BNE LR3 CR0 value_history ;;
{% endif %}
{% endif %}
{% if in2_d2 % 2 %}
    LD.MULT R0 LR8 {{ cr.in2 }} ;;
    {{ copy(cr.qf_in2) }} ; LD.MULT R1 LR6 {{ cr.out0 }} ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.out0 }} ;;
{% endif %}
{% if in2_d3 == 64 and value_offset % 64 == 0 %}
    {{ number('LR5', 2 * (in2_d2 % 2)) }}
    {{ number('LR8', 192) }}
    BNE LR7 LR8 value_low ;;
    {{ number('LR8', 128) }}
    MULT.VE LR8 CR1 0 LR0 {{ full }} {{ cr.out0_format }}.L ; ACC.STRIDE 64 off on_inv LR5 ; SET LR7 LR8 ; INC LR6 1 ; B value_store ;;
value_low:
    MULT.VE LR7 CR1 0 LR0 {{ full }} {{ cr.out0_format }}.L ; ACC.STRIDE 64 off on LR5 ;;
    INC LR7 64 ;;
value_store:
    {{ store(a2, full, cr.qf_out2, cr.out2, 'LR2') }} ;;
    INC LR2 1 ; DEC LR4 1 ; INC LR1 1 ;;
{% else %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    ADDBI LRD12 {{ in2_d3 * (in2_d2 % 2) }} ;;
    {{ number('LR5', in2_d3) }}
value_channel:
    {{ scalar() }} ; DEC LR5 1 ;;
    {{ advance('value') }}
    BEQ LR5 CR0 value_store ;;
    ADDBI LRD12 1 ; LD.MULT R1 LR6 {{ cr.out0 }} ; B value_channel ;;
value_store:
    {{ store(a2, full, cr.qf_out2, cr.out2, 'LR2') }} ;;
    INC LR2 1 ; DEC LR4 1 ; INC LR1 1 ;;
{% endif %}
    BNE LR4 CR0 value_head ;;
    {{ number('LR3', in2_d1 * (in2_d2 - 1)) }}
    ADD LR1 LR1 LR3 ;;
    {{ batch_end('value_batch') }}
    HALT ;;
