{# Reduce three weight digits across K lanes, directly into the output lane. #}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% macro dot_chunk(slot, chunk, last) %}
    MULT.RC.VV LR0 {{ slot }} 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if chunk == 0 %}.FIRST{% endif %} LR3 {{ f }} ; {{ next_weight() }} ; INC LR3 1 ;;
    MULT.RC.VV LR0 {{ slot }} 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; {{ next_weight() }} ;;
    MULT.RC.VV LR0 {{ slot }} 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }}{% if not last %} ; {{ next_weight() }}{% endif %}
{%- endmacro %}
{% macro next_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% if chunks <= 2 %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 LR14 ; SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ; DEC LR4 1 ;;
row:
    SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR2 LR6 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% if chunks == 2 %}
    LD.MULT R1 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% endif %}
    SET LR3 CR0 ; {{ next_weight() }} ;;
    DEC LR3 1 ; SET LR9 CR0 ;;
    INC LR9 126 ;;
dot:
    {{ dot_chunk('R0', 0, false) }}{% if chunks == 2 %} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; {{ next_weight() }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; {{ next_weight() }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; {{ next_weight() }}{% endif %} ; BLT.S LR3 LR9 dot ;;
    {{ dot_chunk('R0', 0, chunks == 1) }} ;;
{% if chunks == 2 %}
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; {{ next_weight() }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; {{ next_weight() }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ f }} {{ cr.qf_out0 }}.L {{ cr.residual }} LR0 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% else %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 LR14 ; SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ;;
{% for j in range((k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ [128, k - 128*j] | min - 1 }} ;;
lane_{{ j }}:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BLT.S LR3 LR9 next_{{ j }} ;;
    B done_{{ j }} ;;
next_{{ j }}:
    INC LR3 1 ; B lane_{{ j }} ;;
done_{{ j }}:
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.residual }} LR0 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% endif %}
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
{% macro transpose_stage(s) %}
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
    SET LR5 LR4 ; INC LR11 63 ; LD.MULT R0 LR2 {{ base }} ;;
    INC LR5 64 ; INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }} ;;
butterfly_{{ s }}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on on LR0 ; INC LR2 {{ step }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on on LR7 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR0 ; LD.MULT R0 LR2 {{ base }} ; INC LR5 1{% if s == 0 %} ; BEQ LR11 CR1 butterfly_last_pair{% endif %} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR5 ; LD.MULT R1 LR2 {{ base }} ; INC LR2 {{ step }} ; DEC LR11 1 ; BNE LR11 CR0 butterfly_{{ s }} ;;
{% if s == 0 %}
    B butterfly_done ;;
butterfly_last_pair:
    BEQ LR8 CR0 butterfly_partial ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR5 ; INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }} ; B butterfly_last ;;
butterfly_partial:
    {# Keep the previous R1 as a placeholder for the missing time row. #}
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 on_inv on LR7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} LR5 ;;
butterfly_last:
{% for mode, dst in [('on', 'LR4'), ('on_inv', 'LR5')] %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ mode }} on LR0 ; INC {{ dst }} 1 ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ mode }} on LR7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.residual }} {{ dst }} ;;
{% endfor %}
butterfly_done:
{% endif %}
{% endmacro %}
{% macro finish_transpose(h, partial=false) %}
{% set label = 'finish_' ~ h ~ ('_partial' if partial else '') %}
    SET LR2 CR0 ; SET LR11 CR0 ; SET LR9 LR5 ;;
    INC LR2 1 ; INC LR11 32 ; LD.MULT R0 LR2 {{ cr.residual }} ;;
    {{ advance('LR9', (out1_d3 - 1) * seq_tiles) }}
{{ label }}:
{% for p in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ h }} on {{ ['LR0', 'LR7', 'LR10', 'LR4'][p] }}{% if p < 3 %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.residual }}{% if p == 2 %} ; DEC LR11 1{% endif %}{% elif partial %} ; LD.MULT R0 LR15 {{ cr.out0 }} ; INC LR1 1{% else %} ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5{% endif %} ;;
{% endfor %}
{% if partial %}
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R0 LR0 {{ cr.residual }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} LR9 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.residual }} ; INC LR9 {{ seq_tiles }} ; INC LR5 {{ seq_tiles }} ; BNE LR11 CR0 {{ label }} ;;
{% endmacro %}
{% if vector_cache %}
    SET LR12 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR7 1 ;;
    INC LR14 {{ in1_d1 - 1 }} ; INC LR8 {{ seq_tiles - 1 }} ; SET LR1 CR0 ;;
    DEC LR1 1 ; SET LR15 CR0 ; SET LR3 CR0 ;;
    INC LR3 127 ;;
    {{ advance('LR15', (n - 1) // 128) }}
cache_chunk:
{% for s in range(5) %}
    {{ transpose_stage(s) }}
{% endfor %}
    SET LR5 LR6 ; SET LR10 CR0 ; SET LR4 CR0 ;;
    INC LR10 2 ; INC LR4 3 ; BEQ LR8 CR0 cache_partial ;;
    {{ finish_transpose('on') }}
    {{ finish_transpose('on_inv') }}
    {{ advance('LR12', 128 * in1_d1) }}
    INC LR6 1 ; DEC LR8 1 ; B cache_chunk ;;
cache_partial:
    {{ finish_transpose('on', true) }}
    {{ finish_transpose('on_inv', true) }}
    BEQ LR14 CR0 cache_end ;;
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
    DEC LR5 1 ;;
channel_{{ h }}_{{ rep }}:
    SET LR2 CR0 ;;
    INC LR2 {{ h }} ;;
{% for chunk in range((in1_d2 + 127) // 128) %}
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
    INC LR3 1 ; BLT.S LR3 LR11 channel_{{ h }}_{{ rep }} ;;
{% endfor %}
{% endif %}
    HALT ;;
