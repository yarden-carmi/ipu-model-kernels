{% macro vec(idx='LR0') %}MULT.RC.VE {{ idx }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endmacro %}
{% macro store(base, ptr, ds=cr.full, qf=cr.qf_in0, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ qf }}.L {{ base }} {{ ptr }}{% endmacro %}
{% macro output(base=cr.out0) %}{{ store(base, 'LR15', cr.full if base == cr.out0 and in0_d1 == 128 and in0_d3 <= 128 else cr.pair_valid, cr.qf_in0 if base != cr.out0 else cr.qf_out0, 'identity' if base != cr.out0 else act_out0 | default('identity')) }}{% endmacro %}
{% if (in0_d1 == 64 and in0_d3 <= 128) or (in0_d1 == 128 and in0_d0 == 1 and in0_d2 <= 28 and in0_d3 <= 56) %}
{# Pool pairs of channels and pack their even lanes in one scratch row. #}
{% macro pool(ptr, extra='') %}
    {{ vec() }} ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
    {{ vec('LR4') }} ; ACC.MAX ;;
    {{ vec('LR3') }} ; ACC.MAX ; ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR14 ;;
    {{ vec('LR5') }} ; ACC.MAX ; {{ store(cr.stage, ptr, cr.full) }}{{ extra }} ;;
{% endmacro %}
{# Trade the lowest pixel lane bit for the lowest channel row bit.
   The last prefetch lands in scratch padding and is not consumed. #}
{% macro shuffle(tag, src, dst, nextsrc) %}
{% if in0_d1 == 128 %}
{% for parity in ['on', 'on_inv'] %}
    SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ src }} LR0 {% if loop.first %}; SET LR9 CR0{% endif %} ;;
{{ tag }}_{{ parity }}:
    {{ vec() }} ; ACC.STRIDE 16 {{ parity }} off LR0 ; LD.MULT.CYCLIC LR1 {{ src }} LR3 ; INC LR1 1 ;;
    {{ vec('LR3') }} ; ACC.STRIDE 16 {{ parity }} off LR11 ; LD.MULT.CYCLIC LR1 {{ src }} LR0 ; INC LR1 1 ; INC LR9 1 ; {{ store(dst, 'LR9') }} ; BLT.S LR1 LR7 {{ tag }}_{{ parity }} ;;
{% endfor %}
{% else %}
{% for parity in ['on', 'on_inv'] %}
{% set firstparity = loop.first %}
{% for n in range(16) %}
    {{ vec() }} ; ACC.STRIDE 16 {{ parity }} off LR0 ; LD.MULT.CYCLIC LR1 {{ src }} LR3 ; INC LR1 1 {% if firstparity and loop.first %}; SET LR9 CR0{% endif %} ;;
    {{ vec('LR3') }} ; ACC.STRIDE 16 {{ parity }} off LR11 ; LD.MULT.CYCLIC LR1 {{ (src if firstparity else nextsrc) if loop.last else src }} LR0 ; {{ 'SET LR1 CR1' if loop.last else 'INC LR1 1' }} ; INC LR9 1 ; {{ store(dst, 'LR9') }} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}
{% for half in range(2 if in0_d1 == 128 else 1) %}
    SET LR0 CR0 ; SET LR3 {{ cr.slot128 }} ; SET LR4 CR1 ;;
    ADD LR5 LR3 CR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 32 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    INC LR8 33 ; INC LR11 2 ; SET LR12 CR0 ;;
    INC LR12 30 ; SET LR15 {{ cr.width if in0_d1 == 128 and half else 'CR0' }} ; SET LR13 {{ cr.output_rows if half else 'CR0' }} ;;
{% if in0_d1 == 128 and half == 0 %}
    INC LR15 34 ;;
{% endif %}
    DEC LR15 1 ;;
batch_{{ half }}:
    SET LR10 CR0 ; SET LR6 LR13 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
scanline_{{ half }}:
    SET LR1 LR6 ; ADD LR2 LR6 CR1 ; SET LR9 CR0 ;;
pack_{{ half }}:
    {{ pool('LR7', ' ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0') }}
    {{ pool('LR8', ' ; LD.MULT.CYCLIC LR7 ' ~ cr.stage ~ ' LR3') }}
    {{ vec('LR3') }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR8 {{ cr.stage }} LR0 ;;
    {{ vec() }} ; ACC.STRIDE 64 on off LR11 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR9 1 ; {{ store(cr.pooled, 'LR9') }} ; BLT.S LR9 LR12 pack_{{ half }} ;;
    {{ pool('LR7', ' ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0') }}
    {{ pool('LR8', ' ; LD.MULT.CYCLIC LR7 ' ~ cr.stage ~ ' LR3') }}
    {{ vec('LR3') }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR8 {{ cr.stage }} LR0 ;;
    {{ vec() }} ; ACC.STRIDE 64 on off LR11 ; LD.MULT.CYCLIC LR1 {{ cr.pooled }} LR0 ; SET LR1 CR1 ; INC LR9 1 ; {{ store(cr.pooled, 'LR9') }} ;;
    {{ shuffle('a' ~ half, cr.pooled, cr.stage, cr.stage) }}
    {{ shuffle('b' ~ half, cr.stage, cr.pooled, cr.pooled) }}
    {{ shuffle('c' ~ half, cr.pooled, cr.stage, cr.stage) }}
    {{ shuffle('d' ~ half, cr.stage, cr.pooled, cr.pooled) }}
    {{ shuffle('e' ~ half, cr.pooled, cr.stage, cr.stage) }}
{# Bit x5 is the only pixel bit still on the lanes; x0..x4 are
   the scratch row offset minus one. #}
{% for block in range(2) %}
{% if block * 32 < out0_d3 %}
{% for x in range([32, out0_d3 - block * 32] | min) %}
{% macro final(x, next) %}
    {{ vec('LR3' if x % 2 else 'LR0') }} ; ACC.STRIDE 16 {{ 'on_inv' if block % 2 else 'on' }} off LR0 ; {{ output(cr.stage if in0_d1 == 128 else cr.out0) }} ; INC LR15 1{{ next }} ;;
{% endmacro %}
{% if x == 0 and in0_d1 == 128 %}
    SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.stage }} LR0 ;;
{% endif %}
    {{ final(x, (' ; LD.MULT.CYCLIC LR1 ' ~ cr.stage ~ (' LR0' if x % 2 else ' LR3') ~ ' ; INC LR1 1') if not loop.last else (' ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 ' ~ cr.stage ~ ' LR0' if block == 0 and out0_d3 > 32 else '')) }}
{% endfor %}
{% endif %}
{% endfor %}
    INC LR6 2 ; INC LR10 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    BLT.S LR10 {{ cr.out0_d2 }} scanline_{{ half }} ;;
{% if in0_d1 == 64 %}
    ADD LR13 LR13 {{ cr.batch_rows }} ; BLT.S LR15 {{ cr.output_rows }} batch_{{ half }} ;;
{% endif %}
{% endfor %}
{% if in0_d1 == 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.slot128 }} ; SET LR4 {{ cr.width }} ; SET LR11 CR0 ;;
    SET LR15 CR0 ;;
    INC LR1 34 ; INC LR2 34 ;;
    INC LR11 2 ; DEC LR15 1 ; LD.MULT.CYCLIC LR1 {{ cr.stage }} LR0 ;;
merge:
    {{ vec() }} ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR4 {{ cr.stage }} LR3 ;;
    {{ vec('LR3') }} ; ACC.STRIDE 64 off on LR11 ; LD.MULT.CYCLIC LR2 {{ cr.stage }} LR0 ; INC LR4 1 ; INC LR2 1 ; INC LR15 1 ; {{ store(cr.out0, 'LR15', cr.full, cr.qf_out0, act_out0 | default('identity')) }} ; BLT.S LR15 {{ cr.batch_rows }} merge ;;
{% endif %}
    HALT ;;
{% else %}
{# Small/general channel counts: reduce each 2x2 window directly into
   the channel lane of its final output row. #}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
fallback_batch:
    SET LR6 LR13 ; SET LR10 CR0 ;;
fallback_y:
    SET LR11 CR0 ; SET LR12 CR0 ;;
fallback_x:
{% if in0_d1 == 128 and in0_d3 <= 128 %}
{# RC windows may begin within three lanes of a 16-lane boundary.
   At x modulo 8 equal to 0, 1, or 7, aggregate each input row's
   two adjacent pixels together; use scalar taps for the other x. #}
{% for x in range(8) %}
{% if x in [0, 1, 7] %}
    SET LR1 LR6 ; ADD LR2 LR6 CR1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    SET LR4 LR11 ; ADD LR5 LR11 {{ cr.slot128 }} ; SET LR8 {{ cr.slot128 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
fallback_pair_{{ x }}:
    {{ vec('LR4') }} ; AGG.MAX.FIRST LR9 {{ cr.pair_valid }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR8 ; ADD LR1 LR1 LR14 ; INC LR9 1 ;;
    {{ vec('LR5') }} ; AGG.MAX LR9 {{ cr.pair_valid }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR14 ; BLT.S LR9 LR7 fallback_pair_{{ x }} ;;
{% else %}
    SET LR1 LR6 ; ADD LR2 LR6 CR1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    SET LR4 LR11 ; ADD LR5 LR11 CR1 ; ADD LR8 LR11 {{ cr.slot128 }} ;;
    ADD LR3 LR8 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fallback_scalar_{{ x }}:
{% for idx in ['LR4', 'LR5', 'LR8', 'LR3'] %}
    MULT.EE {{ idx }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR9 {{ cr.full }}.L{% if loop.first %} ; LD.MULT R1 LR2 {{ cr.in0 }} ; ADD LR1 LR1 LR14 ; INC LR9 1{% elif loop.last %} ; ADD LR2 LR2 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR9 LR7 fallback_scalar_{{ x }}{% endif %} ;;
{% endfor %}
{% endif %}
    {{ output() }} ; INC LR15 1 ; INC LR11 2 ; INC LR12 1 ;;
    BGE.S LR12 {{ cr.width }} fallback_x_done ;;
{% endfor %}
    BEQ LR0 LR0 fallback_x ;;
fallback_x_done:
{% else %}
    SET LR1 LR6 ; ADD LR2 LR6 {{ cr.row_step }} ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
    SET LR4 LR11 ; ADD LR5 LR11 CR1 ; ADD LR8 LR11 {{ cr.slot128 }} ;;
    ADD LR3 LR8 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fallback_channel:
{% for idx in ['LR4', 'LR5', 'LR8', 'LR3'] %}
    MULT.EE {{ idx }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR9 {{ cr.full }}.L{% if loop.first %} ; LD.MULT R1 LR2 {{ cr.in0 }} ; ADD LR1 LR1 LR14 ; INC LR9 1{% elif loop.last %} ; ADD LR2 LR2 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR9 LR7 fallback_channel{% endif %} ;;
{% endfor %}
    {{ output() }} ; INC LR15 1 ; INC LR11 2 ; INC LR12 1 ;;
{% if in0_d3 > 128 %}
    BLT.S LR11 {{ cr.slot128 }} fallback_no_wrap ;;
    SET LR11 CR0 ; INC LR6 1 ;;
fallback_no_wrap:
{% endif %}
    BLT.S LR12 {{ cr.width }} fallback_x ;;
{% endif %}
{% if in0_d3 > 128 %}
    DEC LR6 1 ;;
{% endif %}
    ADD LR6 LR6 {{ cr.row_step }} ; INC LR10 1 ;;
    ADD LR6 LR6 {{ cr.row_step }} ;;
    BLT.S LR10 {{ cr.out0_d2 }} fallback_y ;;
    ADD LR13 LR13 {{ cr.batch_rows }} ; BLT.S LR15 {{ cr.output_rows }} fallback_batch ;;
    HALT ;;
{% endif %}
