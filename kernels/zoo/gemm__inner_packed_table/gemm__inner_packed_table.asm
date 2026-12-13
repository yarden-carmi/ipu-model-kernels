    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR5 CR0 ;;
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% set tiles = (n + 127) // 128 %}
{% set stride = tiles * out0_d2 %}
{% set packed_pitch = k <= 128 and 129 < n < 256 and n % 128 < k and m > 1 and (in0_d2 + 128 // in0_d3 - 1) // (128 // in0_d3) < 32768 %}
{% set gathered = act_out0 == 'hardswish' and packed_pitch %}
{% set small_pitch = (in0_d2 + 128 // in0_d3 - 1) // (128 // in0_d3) < 32768 %}
{% set pitch = cr.pitch_config ~ ('.L' if small_pitch else '') %}
{% set weight_span = cr.weight_config ~ ('.L' if packed_pitch else '') %}
{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set average = act_out0 in ['hardsigmoid', 'hardswish'] %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 11 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    DEC LR1 9 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endif %}
{% if gathered %}
    BNE {{ iq }} {{ cr.full }}.H batch ;;
    BNE {{ oq }} {{ cr.full }}.H batch ;;
    SET LR1 {{ weight_span }} ; DEC LR9 3 ;;
    ADD LR1 LR1 LR1 ;;
{% endif %}
batch:
{% if in0_d2 * in0_d3 >= 32768 %}
    SET LR12 CR0 ;;
{% for bit in range(22, -1, -1) %}
    ADD LR12 LR12 LR12 ;;
{% if (in0_d2 * in0_d3 // (2 ** bit)) % 2 %}
    INC LR12 1 ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR12 {{ cr.channel_config }}.L ;;
{% endif %}
    SET LR2 LR13 ; SET LR8 CR0 ;;
row:
    {{ number('LR5', out0_d3) }}
pixel:
{% if gathered %}
    BNE {{ oq }} {{ cr.full }}.H direct_pixel ;;
    BEQ {{ iq }} {{ cr.full }}.H gathered_pixel ;;
direct_pixel:
{% endif %}
    # LR8 selects a pixel in the original packed input row. Each tile
    # accumulates 128 output channels for that pixel.
    SET LR11 CR0 ; SET LR14 CR0 ;;
tile:
    LD.MULT R0 LR11 {{ cr.b }} ; SET LR1 LR11 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR4 LR2 ; SET LR6 LR14 ; SET LR7 LR9 ;;
{% if act_out0 == 'hardsigmoid' and k > 128 %}
    B split_dot ;;
{% elif act_out0 == 'hardswish' %}
    {{ number('LR1', 296) }}
    BLT.S LR1 {{ cr.qf_out0 }}.L precise_dot ;;
{% endif %}
    BNE {{ cr.qf_in0 }}.L {{ cr.full }}.H split_dot ;;
    # E1 has enough mantissa bits for unsplit weights. Other formats
    # accumulate the high and residual rows separately.
    ADD LR6 LR6 {{ weight_span }} ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BEQ LR7 CR0 fast_last ;;
fast_tap:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 2 ; ADD LR4 LR4 {{ pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S CR0 LR7 fast_tap ;;
fast_last:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 2 ;;
    SUB LR14 LR6 {{ weight_span }} ; B activate ;;
split_dot:
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; DEC LR7 1 ;;
{% macro dot(load_next) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {% if load_next %}; ADD LR4 LR4 {{ pitch }}{% endif %} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 {% if load_next %}; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR7 1{% endif %} ;;
{% endmacro %}
    BEQ LR7 CR0 last_tap ;;
tap:
    {{ dot(true) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S CR0 LR7 tap ;;
last_tap:
    {{ dot(false) }}
    SET LR14 LR6 ;;
{% if act_out0 == 'hardswish' %}
    B activate ;;
precise_dot:
    {{ number('LR1', tiles * k * 4 + (k + n % 128 + 8 if k <= 128 and 129 < n < 256 and n % 128 < k and m > 1 else 0)) }}
    ADD LR6 LR6 LR1 ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% macro precise_tap(next) %}
{% for digit in range(3) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR6 1
    {% if not loop.last %}; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0
    {% elif next %}; ADD LR4 LR4 {{ pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR7 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    BEQ LR7 CR0 precise_last ;;
precise_taps:
    {{ precise_tap(true) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S CR0 LR7 precise_taps ;;
precise_last:
    {{ precise_tap(false) }}
    SUB LR14 LR6 LR1 ;;
{% endif %}
activate:
{% if act_out0 == 'hardsigmoid' %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 15 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.channel_config }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.channel_config }}.H ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% elif act_out0 == 'hardswish' %}
    SET LR1 CR0 ;; INC LR1 14 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    {{ number('LR1', 296) }}
    BLT.S LR1 {{ cr.qf_out0 }}.L gate_swish ;;
    BEQ {{ cr.qf_in0 }}.L {{ cr.full }}.H generic_store ;;
{% endif %}
{% if average %}
    # Average evenly spaced sub-bin samples to retain small activation values.
    SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 9 ;;
    LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
    INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
    DEC LR1 8 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(2) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 {% endif %} ;;
{% endfor %}
{% set activation = 'identity' %}
{% else %}
{% set activation = 'generic' %}
{% endif %}
{% macro store_tiles(fn, suffix) %}
{% if suffix == 'gate' %}
    {{ number('LR1', 3 * (tiles - 1)) }}
    BEQ LR11 LR1 last_tile_{{ suffix }} ;;
{% else %}
    BEQ LR14 {{ weight_span }} last_tile_{{ suffix }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR11 3 ; B tile ;;
last_tile_{{ suffix }}:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.spatial_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if act_out0 == 'hardswish' and suffix == 'main' %}; B advance_pixel{% endif %} ;;
{% endmacro %}
    {{ store_tiles(activation, 'main') }}
{% if act_out0 == 'hardswish' %}
generic_store:
    {{ store_tiles('generic', 'fast') }}
    B advance_pixel ;;
gate_swish:
{% set aq = cr.pitch_config ~ '.H' if small_pitch and not packed_pitch else oq %}
{% macro v(op, extra='', q=iq) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }} {{ extra }} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR4 CR0 ;;
    INC LR1 17 ; INC LR4 4 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    {{ v('MAX', '; INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ full ~ ' ' ~ aq ~ ' ' ~ cr.tmp ~ ' LR4') }}
{% for i in range(4) %}
    {{ v('ADD', ('; INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.neg if loop.first else '; INC LR6 1') ~ ' ; ACTIVATE.QUANTIZE generic ' ~ full ~ ' ' ~ aq ~ ' ' ~ cr.tmp ~ ' LR6') }}
{% endfor %}
    INC LR1 1 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ aq }} ; ACC.{{ 'ADD.FIRST' if loop.first else 'ADD' }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% endfor %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ aq }} ; ACC.ADD ; INC LR4 1 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ aq }} {{ cr.tmp }} LR4 ;;
    DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    {{ v('SUB.FIRST', '', aq) }}
    {{ v('MAX', '; LD.MULT R0 LR1 ' ~ cr.neg, aq) }}
    {{ v('SUB', '; INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.neg ~ ' ; INC LR4 2 ; ACTIVATE.QUANTIZE identity ' ~ full ~ ' ' ~ aq ~ ' ' ~ cr.tmp ~ ' LR4') }}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ aq }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ iq }} {{ cr.tmp }} LR4 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.neg }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR4 ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
    {{ v('ADD', '; ACTIVATE.QUANTIZE identity ' ~ full ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR4') }}
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    {{ v('ADD.FIRST', '; LD.MULT R0 LR1 ' ~ cr.neg) }}
    {{ v('SUB', '; ACTIVATE.QUANTIZE identity ' ~ full ~ ' ' ~ aq ~ ' ' ~ cr.tmp ~ ' LR4') }}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    DEC LR4 2 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ aq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ aq }} {{ cr.tmp }} LR4 ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ aq }} ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    {{ v('ADD', '', aq) }}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ aq }} ; ACC.SUB ;;
    {{ store_tiles('identity', 'gate') }}
    B advance_pixel ;;
{% endif %}
{% if gathered %}
{% macro prefetch() %}INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% endmacro %}
{% macro bias_tile(setup) %}
{% for b_digit in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.{{ 'ADD.FIRST' if loop.first else 'ADD' }} ; {{ prefetch() }}
    {% if loop.first %}; {{ setup }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro clamp_store(ds, extra) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; {{ extra }} ;;
{% endmacro %}
gathered_pixel:
    SET LR4 LR2 ; SUB LR7 LR0 CR1 ; SET LR6 LR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather_channel:
    MULT.EE LR8 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR7 {{ cr.pitch_config }}.H ; INC LR7 1 ; ADD LR4 LR4 {{ pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR7 LR9 gather_channel ;;
    MULT.EE LR8 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR7 {{ cr.pitch_config }}.H ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ cr.weight_config }}.H {{ iq }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ bias_tile('SUB LR7 LR0 CR1') }}
gathered_mac:
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; {{ prefetch() }} ; BLT.S LR7 LR9 gathered_mac ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; {{ prefetch() }} ;;
    {{ clamp_store(full, prefetch()) }}
    {{ bias_tile('INC LR3 1 ; SUB LR7 LR0 CR1') }}
{% for group in range((n % 128 + 31) // 32) %}
{% for lane in range([32, n % 128 - 32 * group]|min) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; {{ prefetch() }} ;;
{% endfor %}
{% endfor %}
    {{ clamp_store(cr.spatial_tail ~ '.H', 'INC LR8 1 ; DEC LR12 1 ; DEC LR5 1') }}
    B stepped_pixel ;;
{% endif %}
advance_pixel:
    INC LR8 1 ; DEC LR12 1 ; DEC LR5 1 ;;
stepped_pixel:
{% if out0_d3 > 1 %}
    BEQ LR5 CR0 row_end ;;
    {% if stride - tiles + 1 <= 255 %}
    INC LR3 {{ stride - tiles + 1 }} ; B pixel ;;
    {% else %}
    {{ number('LR6', stride - tiles + 1) }}
    ADD LR3 LR3 LR6 ; B pixel ;;
    {% endif %}
row_end:
{% endif %}
    BEQ LR12 CR0 batch_end ;;
{% if out0_d3 > 1 %}
    {{ number('LR6', stride * (out0_d3 - 1) - 1) }}
    SUB LR3 LR3 LR6 ;;
{% else %}
    INC LR3 1 ;;
{% endif %}
    BNE LR8 {{ cr.spatial_tail }}.L row ;;
    SET LR8 CR0 ; INC LR2 1 ; B row ;;
batch_end:
    INC LR3 1 ;;
next_batch:
    DEC LR15 1 ;; BEQ LR15 CR0 done ;;
    ADD LR13 LR13 LR10 ; B batch ;;
done:
    HALT ;;
