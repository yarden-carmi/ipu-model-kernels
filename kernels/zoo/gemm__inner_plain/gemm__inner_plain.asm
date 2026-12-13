{# Broadcast each input across a full tile of output channels. #}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 LR14 ; SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ;;
{% for j in range((k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ; SET LR9 CR0 ;;
{% set count = [128, k - 128*j] | min %}
    {{ 'DEC LR9 1' if count == 1 else 'INC LR9 ' ~ (count - 2) }} ; DEC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% if j == 0 and k >= 128 and n >= 256 %}
    BNE LR11 {{ cr.tiles }} lane_0 ;;
{# The first tile does not feed the cache append. Its first input row
   needs only the leading weight digit at the output's precision. #}
{% for group in range(4) %}
{% for lane in range(32 if group < 3 else 31) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 2 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% endfor %}
{% endfor %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 2 ; B chunk_end_0 ;;
{% endif %}
lane_{{ j }}:
{% macro digit(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
    {{ digit('; LD.MULT.CYCLIC LR4 ' ~ cr.w ~ ' LR0 ; INC LR3 1 ; BEQ LR3 LR9 last_' ~ j) }}
    {{ digit('; LD.MULT.CYCLIC LR4 ' ~ cr.w ~ ' LR0 ; B lane_' ~ j) }}
last_{{ j }}:
    {{ digit() }}
chunk_end_{{ j }}:
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.out0 }} ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.residual }} LR0 ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% set seq_tiles = (out1_d2 + 127) // 128 %}
{% set vector_cache = in1_d3 == 64 and out1_d3 == 64 and out1_d2 == in1_d2 + 1 and out1_d2 % 128 == 0 and seq_tiles > 1 and seq_tiles <= 8 and in1_d1 <= 4 and in1_d0 == 1 and out1_d0 == 1 and out1_d1 == 2 * in1_d1 %}
{% set qi = cr.qf_in1 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% macro advance(reg, amount) %}
{% for block in range(amount // 127) %}
    INC {{ reg }} 127 ;;
{% endfor %}
{% if amount % 127 %}
    INC {{ reg }} {{ amount % 127 }} ;;
{% endif %}
{% endmacro %}
{% macro transpose_stage(s, tail) %}
{# Move the low channel bit into the row index and the low time bit
   into lane bit 5. Alternate scratch banks, leaving row zero for GEMM. #}
{% set step = in1_d1 if s == 0 else 1 %}
{% set base = cr.in1 if s == 0 else cr.residual %}
{% set src = 1 if s % 2 else 129 %}
    SET LR2 {{ 'LR12' if s == 0 else 'CR0' }} ; SET LR11 CR0 ; SET LR4 CR0 ;;
{% if s % 2 != 0 %}
    INC LR4 128 ;;
{% endif %}
{% if s != 0 %}
    {{ advance('LR2', src) }}
{% endif %}
    SET LR5 LR4 ; INC LR11 {{ 62 if tail and s == 0 else 63 }} ; LD.MULT R0 LR2 {{ base }} ;;
    INC LR5 64 ; INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }} ;;
butterfly_{{ s }}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on on LR0 ; INC LR2 {{ step }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on on LR7 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR0 ; LD.MULT R0 LR2 {{ base }} ; INC LR5 1 {% if tail and s == 0 %}; BEQ LR11 CR0 pad_last{% endif %} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR5 ; LD.MULT R1 LR2 {{ base }} ; INC LR2 {{ step }} ; DEC LR11 1 ; BNE LR11 CR0 butterfly_{{ s }} ;;
{% if tail and s == 0 %}
    B butterfly_done ;;
pad_last:
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR5 ; BEQ LR8 CR0 load_last ;;
    INC LR2 {{ step }} ;;
load_last:
    LD.MULT R1 LR2 {{ base }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on on LR0 ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on on LR7 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR0 ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR7 ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR5 ;;
butterfly_done:
{% endif %}
{% endmacro %}
{% macro pair_pack(base, step, next0, next1, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 off on LR0{% if next0 %} ; INC LR2 {{ step }} ; LD.MULT R0 LR2 {{ base }}{% endif %} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 off on LR10 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qi }} {{ cr.residual }} LR4{% if next1 %} ; INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }}{% endif %}{{ extra }} ;;
{% endmacro %}
{% macro packed_stage(s, tail=false, suffix='') %}
{# Pack adjacent 64-lane time rows first, then exchange one row bit
   with one lane bit per stage. Full rows stay full throughout. #}
{% set base = cr.in1 if s == 0 else cr.residual %}
{% set step = in1_d1 if s == 0 else 1 %}
    SET LR2 {{ 'LR12' if s == 0 else 'CR1' }} ; SET LR11 CR0 ; SET LR4 CR0 ;;
{% if s % 2 == 1 %}
    INC LR4 128 ;;
{% elif s > 0 %}
    INC LR2 128 ;;
{% endif %}
{% if s == 6 %}
    SET LR4 LR6 ;;
{% endif %}
    SET LR5 LR4 ; INC LR11 {{ (61 if tail else 63) if s == 0 else 31 }} ; LD.MULT R0 LR2 {{ base }} ;;
    {{ advance('LR5', 32 * seq_tiles if s == 6 else 32) }}
{% if s == 6 %}
    SET LR3 LR4 ; SET LR9 LR5 ;;
    {{ advance('LR3', 63 * seq_tiles) }}
    {{ advance('LR9', 63 * seq_tiles) }}
{% endif %}
{% if s == 6 and tail %}
    SET LR7 LR1 ; INC LR1 32 ; SET LR8 CR0 ;;
    INC LR8 127 ;;
{% endif %}
    INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }} ;;
{% set label = 'packed_' ~ s ~ suffix %}
{{ label }}:
{% if s == 0 %}
    {{ pair_pack(base, step, true, true, ' ; DEC LR11 1 ; BNE LR11 CR0 ' ~ label) }}
{% if tail %}
    {# The final pair has no second cache row: overwrite its last lane later. #}
    {{ pair_pack(base, step, true, false) }}
    {{ pair_pack(base, step, false, false) }}
{% endif %}
{% else %}
{% for parity in range(2) %}
{% set h = 'off' if s == 0 else ('on' if parity == 0 else 'on_inv') %}
{% set v = 'on' if s == 0 else 'off' %}
{% set dst = 'LR4' if parity == 0 else 'LR5' %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ h }} {{ v }} LR0{% if (not tail and parity == 0) or (tail and parity == 1) %} ; INC LR2 {{ step }}{% endif %}{% if not tail and parity == 1 %} ; LD.MULT R0 LR2 {{ base }}{% endif %} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ h }} {{ v }} LR10
{% if s == 6 %}
{% if tail %}
{% set lane = 'LR7' if parity == 0 else 'LR1' %}
    ; LD.MULT R0 LR15 {{ cr.out0 }} ;;
    MULT.EE {{ lane }} CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; LD.MULT R0 LR0 {{ cr.residual }} ;;
    MULT.EE {{ lane }} CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; {{ 'DEC' if parity == 0 else 'INC' }} LR2 {{ step }} ; LD.MULT R0 LR2 {{ base }} ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} {{ dst }} ;;
{% else %}
    ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} {{ dst }}{% if parity == 1 %} ; INC LR2 {{ step }}{% endif %} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} {{ 'LR3' if parity == 0 else 'LR9' }} ; INC {{ dst }} {{ seq_tiles }} ; INC {{ 'LR3' if parity == 0 else 'LR9' }} {{ seq_tiles }}
{% if tail %}
{% if parity == 1 %}
    ; INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }} ;;
    INC LR1 1 ; DEC LR11 1 ; BNE LR11 CR0 {{ label }}
{% else %}
    ; INC LR7 1
{% endif %}
{% endif %}
{% else %}
    ; INC {{ dst }} 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qi }} {{ cr.residual }} {{ dst }}
{% endif %}
{% if not tail and parity == 1 %}
{% if s == 0 %}
    ; LD.MULT R0 LR2 {{ base }} ;;
{% endif %}
    {% if s != 6 %} ; INC LR2 {{ step }} ;{% else %};{% endif %} LD.MULT R1 LR2 {{ base }} ; DEC LR11 1 ; BNE LR11 CR0 {{ label }}
{% endif %}
    ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% if vector_cache %}
    SET LR15 LR5 ; SET LR12 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR1 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
    INC LR14 {{ in1_d1 - 1 }} ; INC LR8 {{ seq_tiles - 1 }} ;;
cache_chunk:
    BEQ LR8 CR0 cache_tail ;;
    SET LR10 CR1 ;;
    INC LR10 1 ;;
{% for s in range(7) %}
    {{ packed_stage(s) }}
{% endfor %}
    {{ advance('LR12', 128 * in1_d1) }}
    INC LR6 1 ; DEC LR8 1 ; B cache_chunk ;;
cache_tail:
    SET LR10 CR1 ;;
    INC LR10 1 ;;
{% for s in range(7) %}
    {{ packed_stage(s, s == 0 or s == 6, '_tail') }}
{% endfor %}
{% macro pack_channels(parity, tail) %}
{% set label = 'pack_' ~ parity ~ ('_tail' if tail else '_full') %}
    SET LR2 CR1 ; SET LR11 CR0 ; SET LR5 LR6 ;;
{% if parity == 'on_inv' %}
    {{ advance('LR5', 32 * seq_tiles) }}
{% endif %}
    SET LR9 LR5 ; INC LR11 31 ; LD.MULT R0 LR2 {{ cr.residual }} ;;
    {{ advance('LR9', 63 * seq_tiles) }}
{{ label }}:
{% for lane in range(4) %}
    MULT.VE {{ 'LR0' if lane % 2 == 0 else 'LR13' }} CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ parity }} on {{ ['LR0', 'LR7', 'LR4', 'LR10'][lane] }} ; INC LR2 1
{% if lane == 3 and tail %}
    ; LD.MULT R0 LR15 {{ cr.out0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; LD.MULT R0 LR0 {{ cr.residual }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM LR1 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.residual }} ;;
    INC LR3 1
{% else %}
    ; LD.MULT {{ 'R1' if lane % 2 == 0 else 'R0' }} LR2 {{ cr.residual }}
{% endif %}
{% if lane == 3 %}
    ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5
{% endif %}
    ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR9 ; INC LR5 {{ seq_tiles }} ; INC LR9 {{ seq_tiles }} ; DEC LR11 1 ; BNE LR11 CR0 {{ label }} ;;
{% endmacro %}
    BEQ LR14 CR0 cache_end ; SET LR8 CR0 ;;
    {{ advance('LR6', 2 * out1_d3 * seq_tiles - (seq_tiles - 1)) }}
    {% for i in range((seq_tiles - 1) * in1_d1) %}
    DEC LR12 128 ;;
    {% endfor %}
    INC LR12 1 ; INC LR8 {{ seq_tiles - 1 }} ; DEC LR14 1 ; B cache_chunk ;;
cache_end:
{% else %}
{% for h in range(in1_d1) %}
{% set rep = 0 %}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ in1_d3 - 1 }} ;;
{% for x in range(((h * (out1_d1 // in1_d1) + rep) * out1_d3 * ((out1_d2 + 127) // 128)) // 127) %}
    INC LR5 127 ;;
{% endfor %}
    INC LR5 {{ ((h * (out1_d1 // in1_d1) + rep) * out1_d3 * ((out1_d2 + 127) // 128)) % 127 }} ;;
{% if vector_cache %}
    INC LR5 {{ seq_tiles - 1 }} ;;
{% endif %}
    DEC LR5 1 ;;
channel_{{ h }}_{{ rep }}:
    SET LR2 CR0 ;;
    INC LR2 {{ h }} ;;
{% if vector_cache %}
    ADD LR2 LR2 LR12 ;;
{% endif %}
{% for chunk in range(seq_tiles - 1 if vector_cache else 0, (in1_d2 + 127) // 128) %}
    SET LR4 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    DEC LR4 1 ;;
    INC LR8 {{ [128, in1_d2 - chunk * 128] | min - 2 }} ;;
gather_{{ h }}_{{ rep }}_{{ chunk }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 {{ in1_d1 }} ; INC LR4 1 ; BLT.S LR4 LR8 gather_{{ h }}_{{ rep }}_{{ chunk }} ;;
{% if chunk == (in1_d2 + 127) // 128 - 1 %}
    SET LR9 CR0 ; SET LR10 LR3 ;;
    INC LR9 {{ (n - 1) // 128 }} ; LD.MULT R0 LR9 {{ cr.out0 }} ;;
    INC LR10 {{ h * 64 }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.residual }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; INC LR5 1 ;;
    SET LR9 LR5 ;;
{% for r in range(1, out1_d1 // in1_d1) %}
{% for x in range((out1_d3 * ((out1_d2 + 127) // 128)) // 127) %}
    INC LR9 127 ;;
{% endfor %}
    INC LR9 {{ (out1_d3 * ((out1_d2 + 127) // 128)) % 127 }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR9 ;;
{% endfor %}
{% endfor %}
{% if vector_cache %}
    INC LR5 {{ seq_tiles - 1 }} ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 LR11 channel_{{ h }}_{{ rep }} ;;
{% endfor %}
{% endif %}
    HALT ;;
