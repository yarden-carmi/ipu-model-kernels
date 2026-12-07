{# For two M tiles with a substantially underfilled second tile, switch
   that tile to K-lane dots. Keep the direct path for other shapes. #}
{% if in0_d1 == out0_d1 and in0_d1 % 128 == 0 and k % 128 == 0 and k >= 512 and n % 128 == 0 %}
{# Keep the shared bias block in R1 and cache three K-block boundary
   rows. The final MAC stores its result and primes the next channel. #}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro packed_mac(index='LR0') -%}
    MULT.RC.VE {{ index }} LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC.MODP2 LR3 CR1 7
{%- endmacro %}
{% macro packed_stream(i, extra='') -%}
    {{ packed_mac('LR11' if i == 0 else 'LR0') }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }}{{ extra }} ;;
{%- endmacro %}
{% if in0_d0 > 1 %}
    SET LR1 LR14 ;;
{% endif %}
    SET LR13 {{ cr.tlast }} ; INC LR8 128 ; SUB LR3 LR0 CR1 ;;
packed_tile:
    SUB LR7 LR0 CR1 ; SET LR14 {{ cr.nm1 }} ; SET LR4 LR2 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR9 CR0 ;;
{% for i in range(3) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR9 ; ADD LR4 LR4 LR6 ; INC LR9 128 ;;
{% endfor %}
    SET LR4 LR2 ; SUB LR9 LR8 CR1 ; B packed_group ;;
packed_final:
    {{ packed_stream(124, ' ; ADD LR10 LR10 ' ~ cr.pitch) }}
    {{ packed_stream(125, ' ; SET LR12 CR0') }}
    {{ packed_stream(126, ' ; SET LR11 CR0') }}
    {{ packed_mac() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ qo }} {{ cr.out0 }} LR10 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR4 LR2 ; DEC LR9 1 ; BNE LR9 LR8 packed_channel ;;
packed_group:
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ; INC LR9 128 ; DEC LR14 128 ; BLT.S LR14 CR0 packed_tile_end ;;
packed_channel:
    MULT.EE LR9 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; INC LR12 3 ; SET LR5 {{ cr.Cm1 }} ;;
packed_block:
{% for i in range(31) %}
    {{ packed_stream(i*4) }}{{ packed_stream(i*4+1) }}{{ packed_stream(i*4+2) }}{{ packed_stream(i*4+3, ' ; BEQ LR5 CR0 packed_final' if i == 30 else '') }}
{% endfor %}
    {{ packed_stream(124, ' ; INC LR7 1') }}
    {{ packed_stream(125, ' ; DEC LR5 1') }}
    {{ packed_stream(126, ' ; DEC LR12 1 ; BLT.S LR12 CR1 packed_uncached') }}
    {{ packed_mac() }} ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR11 128 ; ADD LR4 LR4 {{ cr.pitch }} ; B packed_block ;;
packed_uncached:
    {{ packed_mac() }} ; LD.MULT R0 LR7 {{ cr.w }} ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; B packed_block ;;
packed_tile_end:
    INC LR2 1 ; DEC LR13 1 ; BEQ LR13 CR0 packed_next_batch ;;
    SUB LR10 LR10 LR15 ; B packed_tile ;;
packed_next_batch:
{% if in0_d0 > 1 %}
    SUB LR2 LR2 {{ cr.pitch }} ; INC LR10 1 ;;
    ADD LR2 LR2 {{ cr.batch }} ; SUB LR10 LR10 {{ cr.pitch }} ; DEC LR1 1 ;;
    SET LR13 {{ cr.tlast }} ; BNE LR1 CR0 packed_tile ;;
{% endif %}
    HALT ;;
{% elif in0_d1 == out0_d1 and in0_d1 % 128 == 0 and k % 128 == 0 %}
{# Sweep channels within each M tile, keeping the first input row of
   up to three K blocks resident across channels. #}
{% set cached = [3, k // 128] | min %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro product(index='LR0') -%}
    MULT.RC.VE {{ index }} LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD
{%- endmacro %}
{% macro stream(i) %}
    {{ product('LR11' if i == 0 else 'LR0') }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1
    {%- if i == 124 %} ; BEQ LR5 CR0 last_block
    {%- elif i == 126 %} ; BEQ LR12 CR0 uncached_boundary
    {%- endif %} ;;
{% endmacro %}
    SET LR1 LR14 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR8 CR0 ; SET LR14 CR0 ;;
    INC LR8 128 ;;
batch_start:
    SET LR13 {{ cr.tlast }} ;;
tile_start:
    SET LR7 CR0 ; SET LR9 {{ cr.nm1 }} ; SET LR4 LR2 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR8 ; SUB LR10 LR14 {{ cr.pitch }} ; SET LR11 LR8 ;;
{% for i in range(cached-1) %}
    ADD LR4 LR4 LR6 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR11 ;;
{% endfor %}
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
channel_start:
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR4 LR2 ; SET LR5 {{ cr.Cm1 }} ;;
    SET LR11 LR8 ; SET LR12 CR0 ; SET LR3 CR0 ;;
    INC LR12 {{ cached - 1 }} ; DEC LR3 1 ;;
block_start:
{% for i in range(31) %}
    {{ stream(i*4) }}{{ stream(i*4+1) }}{{ stream(i*4+2) }}{{ stream(i*4+3) }}
{% endfor %}
    {{ stream(124) }}{{ stream(125) }}{{ stream(126) }}
    {{ product() }} ; INC LR3 1 ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; INC LR11 128 ;;
    ADD LR4 LR4 {{ cr.pitch }} ; DEC LR12 1 ; SUB LR3 LR0 CR1 ; B cached_reset ;;
cached_reset:
    DEC LR5 1 ; B block_start ;;
uncached_boundary:
    {{ product() }} ; INC LR3 1 ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; SUB LR3 LR0 CR1 ; B cached_reset ;;
last_block:
    {{ product() }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1 ;;
    {{ product() }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1 ; ADD LR10 LR10 {{ cr.pitch }} ;;
    {{ product() }} ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ qo }} {{ cr.out0 }} LR10 ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR0 channel_start ;;
    INC LR14 1 ; INC LR2 1 ; DEC LR13 1 ; BNE LR13 CR0 tile_start ;;
    SUB LR2 LR2 {{ cr.pitch }} ; ADD LR14 LR14 LR15 ;;
    INC LR14 1 ;;
    ADD LR2 LR2 {{ cr.batch }} ; SUB LR14 LR14 {{ cr.pitch }} ; DEC LR1 1 ; BNE LR1 CR0 batch_start ;;
    HALT ;;
{% elif in0_d0 == 1 and in0_d1 == out0_d1 and 128 + 3 <= in0_d1 <= 128 + 96 and k % 128 == 0 %}
{% set m_tail = in0_d1 - 128 %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{# Each butterfly pass exchanges one row-index bit with one lane-index bit.
   Split off lane bit 6 first so the high half need only produce live lanes. #}
{% macro butterfly(id, base, first, dest, count, stride, h, v, src=0, dst=0) %}
    SET LR4 {{ first }} ; SET LR5 CR0 ; SET LR3 LR14 ;;
    INC LR5 {{ count - 1 }} ; INC LR4 {{ src }} ; INC LR3 {{ dst }} ; LD.MULT R0 LR4 {{ base }} ;;
{{ id }}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ h }} {{ v }} LR6 ; INC LR4 {{ stride }} ; LD.MULT R0 LR4 {{ base }} ; BEQ LR5 CR0 {{ id }}_last ;;
    {{ butterfly_high(dest, h, v) }} ; INC LR4 {{ stride }} ; LD.MULT R0 LR4 {{ base }} ; DEC LR5 1 ; B {{ id }} ;;
{{ id }}_last:
    {{ butterfly_high(dest, h, v) }} ;;
{% endmacro %}
{% macro butterfly_high(dest, h, v) %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ h }} {{ v }} LR2 ; INC {{ dest }} 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qi }} {{ cr.transpose }} {{ dest }}
{%- endmacro %}
{% macro transpose_half(id, size, v, start) %}
    {{ butterfly(id ~ '_v', cr.in0, start, 'LR3', 64, 2, 'off', v) }}
{% for s in range(6) %}
{% set span = 2 ** s %}
{% set pairs = 32 // span %}
{% set src = 64 * (s % 2) %}
{% set dst = 64 - src %}
{% for p in range(2) if size > p * span %}
    {{ butterfly(id ~ '_' ~ s ~ '_' ~ p, cr.transpose, 'CR0', 'LR15' if s == 5 else 'LR3', [span, size - p * span] | min * pairs, 1, 'on' if p == 0 else 'on_inv', 'off', src, dst + 32 * p) }}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR1 ;;
    INC LR2 2 ; SET LR9 {{ cr.Cm1 }} ; SET LR15 CR0 ;;
    INC LR15 127 ; SET LR14 CR0 ;;
    DEC LR14 1 ; SET LR6 CR0 ;;
transpose_block:
    {{ transpose_half('lo', [64, m_tail] | min, 'on', 'LR8') }}
{% if m_tail > 64 %}
    {{ transpose_half('hi', m_tail - 64, 'on_inv', 'LR8') }}
{% endif %}
    INC LR8 128 ; BNE LR9 CR0 transpose_next ;;
    B full_setup ;;
transpose_next:
    INC LR8 128 ; DEC LR9 1 ; B transpose_block ;;

{% macro full_mac(i) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1
    {%- if i < 127 %} ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% if i == 126 %} ; BEQ LR5 CR0 full_last{% elif i == 125 %} ; INC LR7 1{% endif %}
    {%- else %} ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR7 {{ cr.w }} ; DEC LR5 1 ; B full_chunk{% endif %} ;;
{% endmacro %}
{% macro start_channels(offset) %}
    SET LR10 CR0 ; SET LR7 CR0 ; SET LR9 {{ cr.nm1 }} ;;
    DEC LR10 {{ offset }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
{% endmacro %}
{% macro seed(start) %}
    MULT.RC.VE LR11 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ; SET LR5 {{ cr.Cm1 }} ; SET LR4 {{ start }} ;;
{% endmacro %}
full_setup:
    SET LR11 CR0 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
    {{ start_channels(2) }}
full_channel:
    {{ seed('CR0') }}
full_chunk:
    SET LR3 LR14 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% for i in range(32) %}
    {{ full_mac(i*4) }}{{ full_mac(i*4+1) }}{{ full_mac(i*4+2) }}{{ full_mac(i*4+3) }}
{% endfor %}
full_last:
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1 ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR10 2 ; DEC LR9 1 ; ACTIVATE.QUANTIZE {{ act }} {{ f }} {{ qo }} {{ cr.out0 }} LR10 ; BNE LR9 CR0 full_channel ;;
tail_setup:
    SET LR12 CR0 ;;
    INC LR12 {{ m_tail - 3 }} ;;
    {{ start_channels(1) }}
tail_channel:
    {{ seed('LR11') }}
tail_chunk:
    SET LR3 LR14 ; INC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.transpose }} LR0 ;;
tail_dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR3 {{ f }} ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.transpose }} LR0 ; BLT.S LR3 LR12 tail_dot ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR3 {{ f }} ; INC LR3 1 ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR4 1 ; DEC LR5 1 ; BNE LR5 CR0 tail_chunk ;;
    INC LR10 2 ; ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR10 ; DEC LR9 1 ; BNE LR9 CR0 tail_channel ;;
    HALT ;;
{% else %}
{# One activation row per K step; the input load leads the multiply pipeline. #}
{% macro mac(i, fin=false) %}
{%- if fin and i == 127 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{%- else %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1{% if fin %} ; BEQ LR3 {{ cr.kend }} final_last{% else %}{% if i == 1 %} ; INC LR7 1{% elif i == 125 %} ; DEC LR5 1{% elif i == 127 %} ; BNE LR5 CR0 chunk{% endif %}{% endif %} ;;
{%- endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR1 LR14 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ; SET LR8 {{ cr.Cm1 }} ;;
    INC LR8 2 ;;
d0_start:
    SET LR9 {{ cr.nm1 }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 1 ; INC LR7 1 ; SET LR13 CR0 ;;
out_start:
    LD.MULT R0 LR7 {{ cr.w }} ; ADD LR4 LR2 LR13 ; SET LR5 {{ cr.Cm1 }} ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR7 1 ; BEQ LR5 CR0 final ;;
chunk:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12 ;;
{% for i in range(32) %}
    {{ mac(i * 4) }}{{ mac(i * 4 + 1) }}{{ mac(i * 4 + 2) }}{{ mac(i * 4 + 3) }}
{% endfor %}
final:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12 ; BLT.S {{ cr.kend }} LR12 final_last ;;
{% for i in range(32) %}
    {{ mac(i * 4, true) }}{{ mac(i * 4 + 1, true) }}{{ mac(i * 4 + 2, true) }}{{ mac(i * 4 + 3, true) }}
{% endfor %}
    BNE LR13 {{ cr.tlast }} out_full ;;
    B out_tail ;;
final_last:
{% for i in range(3) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i < 2 %} ; INC LR3 1{% else %} ; BNE LR13 {{ cr.tlast }} out_full{% endif %} ;;
{% endfor %}
out_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR13 CR0 ;;
    ADD LR7 LR6 LR8 ; ADD LR6 LR6 LR8 ; DEC LR9 1 ; BNE LR9 CR0 out_start ;;
    ADD LR2 LR2 {{ cr.batch }} ; DEC LR1 1 ; BNE LR1 CR0 d0_start ;;
    HALT ;;
out_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; SET LR7 LR6 ; B out_start ;;
{% endif %}
