{# Reduce full input-channel windows into one accumulator lane per output pixel. #}
{% set compact = out0_d3 <= 64 and k == 256 %}
{% macro setup_compact() %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; DEC LR2 1 ; SET LR3 CR0 ;;
    SET LR15 LR1 ; SET LR13 CR0 ;;
    INC LR15 128 ; INC LR13 64 ;;
    SET LR9 LR15 ; SET LR12 LR15 ;;
    INC LR9 128 ; INC LR12 64 ;;
batch:
    SET LR4 CR0 ; SET LR5 {{ cr.out0_d1 }} ;;
{%- endmacro %}
{% if not bias and k <= 256 and out0_d3 <= 32 and not compact %}
{% set chunks = (k + 127) // 128 %}
{% macro no_bias_sweep(chunk, hi, lo) %}
{% for pixel in range(out0_d3) %}
    MULT.RC.VV {{ hi }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if chunk == 0 else '' }} LR11 {{ cr.full }}.L ; {{ 'SET LR11 CR0' if loop.first else 'INC LR11 1' }}{% if loop.first and chunk + 1 == chunks %} ; DEC LR8 1{% endif %} ;;
    MULT.RC.VV {{ lo }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L{% if not loop.last %} ; ADD LR6 LR6 {{ cr.pixel_stride }} ; LD.MULT R0 LR6 {{ cr.in0 }}{% elif chunk + 1 < chunks %} ; ADD LR6 LR7 CR1 ; LD.MULT R0 LR6 {{ cr.in0 }}{% else %} ; ADD LR6 LR6 CR1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BNE LR8 CR0 line{% endif %} ;;
{% endfor %}
{% endmacro %}
    {{ setup_compact() }}
channel:
    SET LR6 LR3 ; SET LR8 {{ cr.out0_d2 }} ; SET LR10 LR4 ; LD.MULT R1 LR10 {{ cr.coeff }} ;;
    INC LR10 1 ; LD.MULT R1 LR10 {{ cr.coeff }} ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR0 ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ;;
{% if chunks == 2 %}
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR15 ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR9 ;;
{% endif %}
line:
    SET LR7 LR6 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ no_bias_sweep(0, 'LR0', 'LR1') }}
{% if chunks == 2 %}
    {{ no_bias_sweep(1, 'LR15', 'LR9') }}
{% endif %}
    ADD LR4 LR4 {{ cr.coeff_stride }} ; DEC LR5 1 ; BNE LR5 CR1 channel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
{% elif compact %}
{% macro sweep(window, final=false) %}
{% for segment in range((out0_d3 + 31) // 32) %}
{% for lane in range([32, out0_d3 - 32 * segment] | min) %}
{% set pixel = 32 * segment + lane %}
    MULT.RC.VV {{ window }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; {{ 'SET LR11 CR0' if pixel == 0 else 'INC LR11 1' }}{% if pixel + 1 < out0_d3 %} ; ADD LR6 LR6 {{ cr.pixel_stride }} ; LD.MULT R0 LR6 {{ cr.in0 }}{% elif not final %} ; SET LR6 LR7 ; LD.MULT R0 LR6 {{ cr.in0 }}{% else %} ; INC LR6 1 ; LD.MULT {{ 'R0' if out0_d3 <= 32 else 'R1' }} LR10 {{ cr.coeff }} ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.digit }} LR0{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% macro scale(slot, scalar, acc='ADD') %}
MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ acc }}
{%- endmacro %}
    {{ setup_compact() }}
channel:
    SET LR6 LR3 ; SET LR8 {{ cr.out0_d2 }} ; SET LR10 LR4 ;;
    LD.MULT R1 LR10 {{ cr.coeff }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR0 ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR15 ; INC LR10 2 ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR9 ; DEC LR10 1 ;;
line:
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR7 LR6 CR1 ; INC LR10 2 ;;
    {{ sweep('LR13') }}
    {{ sweep('LR12', true) }}
    {# Reuse the second weight window for the two digits, then restore it as each digit dies. #}
    LD.MULT.CYCLIC LR0 {{ cr.digit }} LR15 ;;
    {{ scale('LR15', 'CR1', 'SUB') }} ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.digit }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.digit }} LR9 ;;
{% if out0_d3 <= 32 %}
    {# Restore x, then apply the exactly representable gain increment to both digits. #}
    {{ scale('LR15', 'CR1') }} ;;
    {{ scale('LR15', 'LR0') }} ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR15 ; DEC LR10 1 ;;
    {{ scale('LR9', 'LR0') }} ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR9 ; DEC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR8 1 ; BNE LR8 CR1 line ;;
{% else %}
    {{ scale('LR15', 'LR1', 'ADD.FIRST') }} ; LD.MULT R0 LR10 {{ cr.coeff }} ; INC LR10 1 ;;
    {{ scale('LR9', 'LR1') }} ; LD.MULT R1 LR10 {{ cr.coeff }} ; SET LR10 LR4 ;;
    {{ scale('LR15', 'LR0') }} ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR15 ; INC LR10 4 ;;
    {{ scale('LR9', 'LR0') }} ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR9 ; DEC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR8 1 ; BNE LR8 CR1 line ;;
{% endif %}
    ADD LR4 LR4 {{ cr.coeff_stride }} ; DEC LR5 1 ; BNE LR5 CR1 channel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
{% elif k <= 128 and 32 < out0_d3 <= 128 %}
{# Keep both coefficient digits resident for all spatial rows of the channel. #}
{% macro wide_dots(count, repeat=false) %}
{% for j in range(count) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR11 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L{% if repeat or not loop.last %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }}{% if loop.last %} ; DEC LR13 1 ; BNE LR13 CR1 pixels{% endif %}{% else %} ; LD.MULT R1 LR4 {{ cr.coeff }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR8 1 ; BNE LR8 CR1 line{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; DEC LR2 1 ; SET LR3 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 {{ (out0_d3 - 1) // 16 }} ;;
batch:
    SET LR4 CR0 ; SET LR5 {{ cr.out0_d1 }} ;;
channel:
    SET LR6 LR3 ; SET LR8 {{ cr.out0_d2 }} ; SET LR10 LR4 ;;
    LD.MULT R1 LR4 {{ cr.coeff }} ; ADD LR7 LR4 CR1 ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR0 ; INC LR10 2 ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ; INC LR10 1 ;;
line:
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.coeff }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR11 LR0 CR1 ; SET LR13 LR12 ;;
pixels:
    {{ wide_dots(16, true) }}
    {{ wide_dots(1 + (out0_d3 - 1) % 16) }}
    ADD LR4 LR4 {{ cr.coeff_stride }} ; DEC LR5 1 ; BNE LR5 CR1 channel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
{% else %}
{% macro dots(count, branch='', prefetch=false, finish=false) %}
{% for j in range(count) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR11 1{% if loop.last and prefetch %} ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR0 ; INC LR10 1{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L{% if loop.last and prefetch %} ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ; INC LR10 1 ; SET LR6 LR7 ; INC LR7 1{% else %} ; ADD LR6 LR6 {{ cr.pixel_stride }}{% if loop.last and finish %} ; SET LR10 LR4 ; DEC LR8 1 ; LD.MULT.CYCLIC LR13 {{ cr.coeff }} LR1{% endif %}{% if branch or not loop.last %} ; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %}{% if loop.last and branch %} ; DEC LR13 1 ; BNE LR13 CR1 {{ branch }}{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro pixels(count, label, prefetch=false, finish=false) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SUB LR11 LR0 CR1 ;;
{% if count <= 32 %}
    {{ dots(count, prefetch=prefetch, finish=finish) }}
{% else %}
    SET LR13 CR0 ;;
    INC LR13 {{ (count - 1) // 8 }} ;;
{{ label }}:
    {{ dots(8, label) }}
    {{ dots(1 + (count - 1) % 8) }}
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; DEC LR2 1 ; SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 {{ cr.out0_d1 }} ;;
channel:
    SET LR7 LR3 ; SET LR8 {{ cr.out0_d2 }} ;;
{% if out0_d3 <= 32 and k <= 256 %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; SET LR10 LR4 ; SET LR13 LR4 ;;
    INC LR10 1 ; INC LR13 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ;;
{% endif %}
line:
{% if not (out0_d3 <= 32 and k <= 256) %}
    SET LR9 {{ cr.tiles }} ;;
tile:
{% endif %}
{% if not (out0_d3 <= 32 and k <= 256) %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; SET LR10 LR4 ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ;;
{% endif %}
{% if out0_d3 <= 32 and k <= 256 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR0 ; INC LR10 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ; INC LR10 1 ; SET LR6 LR7 ; INC LR7 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR12 LR15 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR6 LR7 ;;
{% endif %}
block:
{% if out0_d3 <= 32 and k <= 256 %}
{% for chunk in range((k + 127) // 128) %}
    {{ pixels(out0_d3, 'unused', not loop.last, loop.last) }}
{% endfor %}
{% else %}
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR0 ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR1 ; INC LR10 1 ; SET LR6 LR7{% if out0_d3 > 128 %} ; BEQ LR9 CR1 tail_pixels{% endif %} ;;
{% if out0_d3 > 128 %}
    {{ pixels(128, 'full_group') }}
    B block_end ;;
{% endif %}
tail_pixels:
    {{ pixels(1 + (out0_d3 - 1) % 128, 'tail_group') }}
block_end:
    INC LR7 1 ; DEC LR12 1 ; BNE LR12 CR1 block ;;
{% endif %}
tile_end:
{% if out0_d3 <= 32 and k <= 256 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR10 1 ; INC LR2 1 ; {% if k <= 128 %}SET LR7 LR6{% else %}SUB LR7 LR6 CR1{% endif %} ; BNE LR8 CR0 line ;;
{% else %}
    SUB LR7 LR6 LR15 ;;
    INC LR7 1 ;;
{% if out0_d3 > 128 %}
    BEQ LR9 CR1 tail_store ;;
    {{ store(cr.full) }}
    DEC LR9 1 ; B tile ;;
{% endif %}
tail_store:
    {{ store(cr.tail) }}
    DEC LR8 1 ; BNE LR8 CR1 line ;;
{% endif %}
    ADD LR4 LR4 {{ cr.coeff_stride }} ; DEC LR5 1 ; BNE LR5 CR1 channel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
{% endif %}
