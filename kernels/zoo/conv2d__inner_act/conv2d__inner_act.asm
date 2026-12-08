{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set ochunks = (out0_d3 + 127) // 128 %}
{% set narrow = chunks == 1 and ochunks == 1 %}
{% set ci = cin // groups %}
{% set co = cout // groups %}
{% set panel = 128 // kw %}
{% set pipelined = narrow and stride == 1 and kh == 3 and kw == 3 and padding == 1 and ci <= 128 and in0_d3 < 128 %}
{% set weight_span = 2 + (1 + stride) * kh * ((ci + panel - 1) // panel) %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}

{# Keep weight digits resident and issue the next channel's load with
   the final MAC. Peel the last channel to avoid an out-of-bounds prefetch.
   The 56-wide case uses a single digit for its middle horizontal tap. #}
{% macro channel_macs(prefetch, tag) %}
{% for x in range(3) %}
{% for digit in range(2) %}
{% if not (in0_d3 == 56 and cin == 64 and cout == 128 and x == 1 and digit == 1) %}
    MULT.RC.VE {{ ['LR9', 'LR0', 'LR11'][x] }} {{ ['LR7', 'LR8'][digit] }} {{ x+1 }} LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC {{ ['LR7', 'LR8'][digit] }} 1 {% if in0_d3 == 56 and cin == 64 and cout == 128 and x == 1 and digit == 0 %}; INC LR8 1 {% endif %}{% if x == 2 and loop.last %}; ADD LR1 LR1 {{ cr.scan_rows }} {% if prefetch %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR4 1 ; BLT.S CR1 LR4 pipe_{{tag}}{% endif %}{% endif %} ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endmacro %}

{% macro scan_pipelined(ky) %}
    SET LR4 LR3 ; SET LR1 LR13 ;;
    {% if ky %}INC LR4 {{ky}} ;;{% endif %}
    BLT.S LR4 CR0 pipe_skip_{{ky}} ;;
    BGE.S LR4 {{ cr.scan_height }} pipe_skip_{{ky}} ; ADD LR1 LR1 LR4 ;;
{% for p in range((ci + panel - 1) // panel) %}
{% set n = [panel, ci - p * panel] | min %}
{% set tag = ky ~ '_' ~ p %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR8 LR10 ; SET LR4 CR0 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; DEC LR7 1 ; DEC LR8 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR5 1 {% if n > 1 %}; INC LR4 {{n-1}}{% endif %} ;;
{% if n > 1 %}
pipe_{{tag}}:
    {{ channel_macs(true, tag) }}
{% endif %}
    {{ channel_macs(false, tag) }}
{% endfor %}
    B pipe_done_{{ky}} ;;
pipe_skip_{{ky}}:
    INC LR5 {{ 2 * ((ci + panel - 1) // panel) }} ;;
pipe_done_{{ky}}:
{% endmacro %}

{# Keep the tap coefficients in R0/R1 while walking input channels.
   Shift the input window in the product itself; load the adjacent tile
   only at a seam. Missing vertical taps skip the entire weight panel. #}
{% macro scan_taps(tile, ky, residual=false) %}
{% set tag = tile ~ '_' ~ ky ~ ('r' if residual else '') %}
    SET LR4 LR3 ; SET LR1 LR13 ; SET LR6 CR0 ;;
    {{ offset('LR4', ky) }}
    BLT.S LR4 CR0 skip_{{tag}} ;;
    BGE.S LR4 {{ cr.scan_height }} skip_{{tag}} ;;
    ADD LR1 LR1 LR4 {% if chunks == 2 %}; ADD LR1 LR1 LR4{% endif %} ;;
    {{ offset('LR1', tile) }}
    {{ offset('LR6', ci) }}
panel_{{tag}}:
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR8 LR10 ;;
    {% if not residual %}LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; SET LR4 CR0 ;;{% else %}SET LR4 CR0 ;;{% endif %}
    INC LR4 {{ panel }} ; DEC LR7 1 ; DEC LR8 1 ;;
    INC LR5 1 ;;
channel_{{tag}}:
{% if tile < chunks %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% if tile > 0 %}; SET LR15 LR1{% elif tile + 1 < chunks %}; SET LR15 LR1{% endif %} ;;
{% else %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
{% if tile > 0 %}
    DEC LR15 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR9 ;;
{% elif tile + 1 < chunks %}
    INC LR15 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR10 ;;
{% endif %}
{% for x in range(kw) %}
{% set dx = x-padding %}
{% set shift = 'LR0' if dx == 0 else 'LR11' if dx == 1 else 'LR9' if dx == -1 else 'LR15' %}
{% if dx == -1 and not narrow %}{% set shift = 'LR15' %}{% endif %}
{% if shift == 'LR15' %}
    SET LR15 CR0 ;;
    {{ 'INC' if dx > 0 else 'DEC' }} LR15 {{ dx|abs }} ;;
{% endif %}
    MULT.RC.VE {{ shift }} LR7 {{ x+1 }} LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if residual and loop.last %}; ADD LR1 LR1 {{ cr.scan_rows }} ; DEC LR6 1{% endif %} ;;
    {% if not residual %}MULT.RC.VE {{ shift }} LR8 {{ x+1 }} LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 {% if loop.last %}; ADD LR1 LR1 {{ cr.scan_rows }} ; DEC LR6 1{% endif %} ;;{% endif %}
{% endfor %}
    DEC LR4 1 ; BEQ LR6 CR0 done_{{tag}} ;;
    BLT.S CR0 LR4 channel_{{tag}} ;;
    B panel_{{tag}} ;;
skip_{{tag}}:
    {{ offset('LR5', (1 if residual else 2) * ((ci + panel - 1) // panel)) }}
done_{{tag}}:
{% endmacro %}

{% macro store_strided() %}
{# Preserve the FP32 sum through the column compaction with residual digits.
   A single temporary quantization would use the discarded columns' scale. #}
{% set sq = cr.scan_scratch_q ~ '.L' %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
{% for d in range(5) %}
    ACTIVATE.QUANTIZE identity {{full}} {{sq}} {{ cr.staged }} LR1 ;;
{% if not loop.last %}
    LD.MULT.CYCLIC LR1 {{ cr.staged }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; ACC.SUB ; INC LR1 1 ;;
{% endif %}
{% endfor %}
    SET LR1 CR0 ; INC LR4 4 ;;
    DEC LR1 1 ;;
{% for d in range(5) %}
    LD.MULT.CYCLIC LR1 {{ cr.staged }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{cr.scan_scratch_q}}.H {{sq}} {{ cr.staged }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% for d in range(5) %}
    LD.MULT.CYCLIC LR1 {{ cr.staged }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; ACC.ADD{{ '.FIRST' if loop.first else '' }} {% if loop.last %}; ACTIVATE.QUANTIZE {{act_out0}} {{cr.scan_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR1 ;;
    {% if narrow %}DEC LR9 1{% else %}INC LR9 192{% endif %} ; INC LR10 128 ; SET LR13 CR0 ;;
    {% if not narrow %}INC LR9 192 ;{% endif %} SET LR14 CR0 ; DEC LR2 1 ;;
    {{ offset('LR14', groups) }}
group:
    SET LR12 CR0 ;;
    {{ offset('LR12', co) }}
output_channel:
    SET LR3 CR0 ;;
    {{ offset('LR3', -padding) }}
output_y:
{% for tile in range(ochunks) %}
    LD.MASK {{ 'LR0' if tile == 0 else 'LR11' }} {{cr.masks}} ;;
    LD.MULT R0 LR5 {{cr.weights}} ;;
    INC LR5 1 ; LD.MULT R1 LR5 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    MULT.EE LR10 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
{% for ky in range(kh) %}
    {% if pipelined %}{{ scan_pipelined(ky) }}{% else %}{{ scan_taps(tile, ky) }}{% endif %}
    {% if stride == 2 %}{{ scan_taps(tile, ky, true) }}{% endif %}
{% endfor %}
{% if stride == 1 %}
    INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.scan_tail ~ '.L' if loop.last else full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% else %}
    {{ store_strided() }}
{% endif %}
{% if not loop.last %}
    {{ offset('LR5', -weight_span) }}
{% endif %}
{% endfor %}
    INC LR3 {{stride}} ;;
    BGE.S LR3 {{cr.scan_end}} channel_done ;;
    {{ offset('LR5', -weight_span) }}
    B output_y ;;
channel_done:
    DEC LR12 1 ;;
    BLT.S CR0 LR12 output_channel ;;
    ADD LR13 LR13 {{cr.scan_group}} ; DEC LR14 1 ;;
    BLT.S CR0 LR14 group ;;
    HALT ;;
