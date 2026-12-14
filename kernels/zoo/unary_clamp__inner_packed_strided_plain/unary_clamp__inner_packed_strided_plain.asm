// Gather one spatial position into channel lanes, then clamp that row.
{% macro compute(ds, branch, already_negated=false) %}
{% if not already_negated %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST {% if out0_d1 == 1 %}; SET LR7 LR9{% endif %} ;;
{% endif %}
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; {{ branch }} ;;
{% endmacro %}
{% set tiled = out0_d1 % 128 == 0 and in0_d3 % 8 == 0 %}
{% set pipelined = out0_d1 == 1 and 2 <= in0_d3 <= 32 %}
{% set packed = pipelined and in0_d3 <= 8 and in0_d0 * in0_d1 * in0_d2 >= 16 %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 {% if out0_d1 == 1 and in0_d3 <= 32 %}; SET LR7 CR0{% endif %} {% if pipelined %}; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R1 LR0 {{ cr.work }} ; DEC LR3 1 {% if out0_d1 > 1 and not tiled %}; SET LR13 CR1{% endif %} {% if pipelined and in0_d3 > 8 %}; INC LR4 {{ in0_d3 - 1 }}{% endif %} ;;
{% if tiled %}
// Gather eight pixels from each source row. Each scratch row holds
// eight consecutive channels, with eight adjacent pixels per channel.
{% macro tile_block(width) %}
    SET LR9 CR0 ;;
1:
    SET LR2 LR12 ; SET LR11 CR0 ; SET LR8 CR0 ;;
    SET LR4 LR13 ; SET LR5 LR15 ; INC LR8 16 ;;
    ADDB LRD4 LR9 ;;
2:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR6 LR13 ; SET LR7 LR15 ;;
{% for c in range(8) %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADD LR2 LR2 {{ cr.row_step }}
{% if loop.last %}
    ; ADDBI LRD6 8 ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR11 ; BNE LR8 CR0 2b ;;
{% else %}
    {% if loop.first %}; DEC LR8 1{% else %}; ADDBI LRD6 8{% endif %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
{% endfor %}
    SET LR8 CR0 ;;
    DEC LR8 7 ;;
    SET LR4 LR13 ; SET LR5 LR15 ;;
{% for _ in range(3) %}
    ADD LR4 LR4 LR4 ; ADD LR5 LR5 LR5 ;;
{% endfor %}
3:
    SET LR2 CR1 ; SET LR6 LR13 ; SET LR7 LR15 ; LD.MULT.CYCLIC LR2 {{ cr.work2 }} LR0 ;;
{% macro collect(first) %}
{% if not first %}4:{% endif %}
    MULT.RC.VE LR0 {{ cr.tail }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.work2 }} LR0 {% if not first %}; ADDBI LRD6 8 ; BLT.S LR2 LR11 4b{% endif %} ;;
{% endmacro %}
    {{ collect(true) }}
    {{ collect(false) }}
    {{ compute(cr.active_full ~ '.L', 'INC LR8 1 ; ADDBI LRD4 1 ; BLT.S LR8 CR0 3b', true) }}
    SET LR8 CR0 ;;
    INC LR8 {{ width - 8 }} ;;
    INC LR9 8 ; BLT.S LR9 LR8 1b ;;
{% endmacro %}
{% for group in range(out0_d1 // 128) %}
    SET LR12 CR0 ; SET LR14 CR0 ;;
{% if group %}
    SET LR2 {{ cr.row_step }} ;;
{% for _ in range(7) %}
    ADD LR2 LR2 LR2 ;;
{% endfor %}
{% for _ in range(group) %}
    ADD LR12 LR12 LR2 ;;
{% endfor %}
{% endif %}
tiled_row_{{ group }}:
{% for block in range((in0_d3 + 127) // 128) %}
    {{ tile_block([128, in0_d3 - block * 128] | min) }}
    INC LR12 1 ;;
{% endfor %}
    INC LR14 1 ; BLT.S LR14 LR1 tiled_row_{{ group }} ;;
{% endfor %}
    HALT ;;
{% elif out0_d1 == 1 and in0_d3 <= 32 %}
{% macro clamp_row() %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ;;
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
{% endmacro %}
{% macro scatter(index, extra='') %}
    MULT.EE {{ index }} {{ cr.row_step }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {{ extra }} ;;
{% endmacro %}
{% if in0_d3 <= 8 %}
    // A physical input row already packs short spatial rows, so clamp it
    // directly and stream its pixels to the channel-lane output rows.
    {% set pack = 128 // in0_d3 %}
    {% set full_rows = in0_d2 // pack %}
    {% set rem = in0_d2 % pack %}
    {% macro emit_row(count, extra='') %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; INC LR12 1 ; SET LR8 CR0 ; SET LR2 CR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR8 1 ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.tail }}.H {{ cr.work }} LR0 {% if count > 1 %}; INC LR2 {{ count - 2 }}{% endif %} ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ;;
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.tail }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.tail }}.H {{ cr.work2 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work2 }} ;;
{% if out0_d3 % in0_d3 == 0 and in0_d3 > 1 %}
    SET LR6 LR13 ; SET LR7 LR15 ; SET LR8 LR13 ;;
    SET LR9 LR15 ; SET LR2 CR0 ;;
    INC LR2 {{ count // in0_d3 - 2 if count // in0_d3 > 1 else 0 }} ;;
{% macro store_pack(next=false) %}
    MULT.VE LR0 {{ cr.row_step }} 0 LR0 {{ cr.active_full }}.H {{ cr.tail }}.H ; ACC.RESHAPE LRD6 LRD8 {{ 8 - in0_d3 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if next %}; ADDBI LRD6 {{ in0_d3 }} ; DEC LR2 1 ; BNE LR2 CR0 5b{% endif %} ;;
{% endmacro %}
    {{ store_pack() }}
{% if count // in0_d3 > 1 %}
5:
    {{ store_pack(true) }}
{% endif %}
{% else %}
1:
    MULT.EE LR8 {{ cr.row_step }} 0 LR0 {{ cr.active_full }}.H {{ cr.tail }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR8 1 {% if count > 1 %}; BLT.S LR8 LR2 1b{% endif %} ;;
{% endif %}
    {{ extra }}
    {% endmacro %}
    SET LR14 CR0 ; DEC LR12 1 ;;
packed_plane:
    {% if full_rows %}
    SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ full_rows - 1 }} ;;
packed_rows:
    {{ emit_row(pack * in0_d3, 'INC LR5 1 ; BLT.S LR5 LR11 packed_rows ;;') }}
    {% endif %}
    {% if rem %}
    {{ emit_row(rem * in0_d3) }}
    {% endif %}
    INC LR14 1 ; BLT.S LR14 LR4 packed_plane ;;
    HALT ;;
{% elif packed %}
    // Pack up to sixteen short rows, then share the two clamp bounds.
    {% set width = in0_d3 %}
    {% set rows = in0_d0 * in0_d1 * in0_d2 %}
    {% set unroll = width == 1 or width == 5 %}
    {% set batch = 25 if width == 5 else 16 %}
    {% set remaining = rows % batch %}
    {% macro pack_word(extra) %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8 - width }} ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 {{ extra }} ;;
    {% endmacro %}
    {% macro packed_pixel(extra='') %}
    MULT.EE LR8 {{ cr.row_step }} 0 LR0 {{ cr.active_full }}.H {{ cr.tail }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR8 1 {{ extra }} ;;
    {% endmacro %}
    {% macro packed_clamp(count, repeat) %}
{% if unroll %}
    SET LR6 LR4 ; SET LR7 LR5 ;;
    {% for row in range(count) %}
    {{ pack_word('' if loop.first else '; ADDBI LRD6 ' ~ width) }}
    {% endfor %}
{% else %}
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR11 CR0 ;;
    {{ pack_word('; SET LR2 CR0') }}
    {% if count > 1 %}
    INC LR2 {{ count - 2 }} ;;
1:
    {{ pack_word('; ADDBI LRD6 ' ~ width ~ ' ; INC LR11 1 ; BLT.S LR11 LR2 1b') }}
    {% endif %}
{% endif %}
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.tail }}.H {{ cr.work }} LR0 ; SET LR11 CR0 ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ; SET LR8 CR0 ;;
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.tail }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.tail }}.H {{ cr.work2 }} LR0 ; DEC LR8 1 ;;
    LD.MULT R0 LR0 {{ cr.work2 }} {% if not unroll %}; INC LR2 1{% endif %} ;;
{% if unroll %}
    {% for row in range(count) %}
    {% set last_row = loop.last %}
    {% for pixel in range(width) %}
    {{ packed_pixel('; BLT.S LR12 LR14 packed_batch' if loop.last and last_row and repeat else '') }}
    {% endfor %}
    {% endfor %}
{% else %}
2:
    {% for pixel in range(width) %}
    {{ packed_pixel('; INC LR11 1 ; BLT.S LR11 LR2 2b' if loop.last and count > 1 else '') }}
    {% endfor %}
    {% if repeat %}
    BLT.S LR12 LR14 packed_batch ;;
    {% endif %}
{% endif %}
    {% endmacro %}
    SET LR4 LR13 ; SET LR5 LR15 ;;
packed_batch:
    {{ packed_clamp(batch, true) }}
    {% if remaining %}
    {{ packed_clamp(remaining, false) }}
    {% endif %}
    HALT ;;
{% elif pipelined %}
    // Keep the previous row in R0 until its final pixel. Clamp the next
    // row in cyclic slots, then reload R0 alongside that final scatter.
    {{ clamp_row() }}
    LD.MULT R0 LR0 {{ cr.work2 }} ;;
scatter_head:
{% for pixel in range(in0_d3 - 1) %}
    {{ scatter('LR5', ('' if loop.first else '; INC LR5 1') ~ (' ; INC LR12 1 ; LD.MULT.CYCLIC LR12 ' ~ cr.in0 ~ ' LR0 ; BLT.S LR12 LR1 single_row' if loop.last else '')) }}
{% endfor %}
    {{ scatter('LR4', '; HALT') }}
single_row:
    {{ clamp_row() }}
    {{ scatter('LR4', '; SET LR5 CR0 ; LD.MULT R0 LR0 ' ~ cr.work2 ~ ' ; B scatter_head') }}
{% else %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
single_row:
    {{ clamp_row() }}
    LD.MULT R0 LR0 {{ cr.work2 }} ;;
    {{ scatter('LR0', '; INC LR12 1 ; LD.MULT.CYCLIC LR12 ' ~ cr.in0 ~ ' LR0 ; BLT.S LR12 LR1 single_row') }}
    HALT ;;
{% endif %}
{% else %}
{% if out0_d1 > 1 %}
    INC LR13 1 ;;
{% endif %}
{% for group in range((out0_d1 + 127) // 128) %}
    SET LR12 CR0 ; SET LR14 CR0 ;;
{% for _ in range(group) %}
    SET LR6 {{ cr.row_step }} ;;
{% for _ in range(7) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
    ADD LR12 LR12 LR6 ;;
{% endfor %}
row_{{ group }}:
{% for block in range((in0_d3 + 127) // 128) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ; SET LR6 CR0 {% if out0_d1 == 1 %}; SET LR7 LR9{% endif %} ;;
    INC LR15 {{ [128, in0_d3 - block * 128] | min - 1 }} {% if out0_d1 == 1 %}; SET LR2 LR12 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
pixel_{{ group }}_{{ block }}:
{% if out0_d1 != 1 %}
    SET LR2 LR12 ; SET LR7 LR9 {% if [128, out0_d1 - group * 128] | min == 128 %}; SET LR8 LR10{% endif %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if [128, out0_d1 - group * 128] | min > 1 %}
{% if [128, out0_d1 - group * 128] | min != 128 %}
    SET LR8 CR0 ;;
    INC LR8 {{ [128, out0_d1 - group * 128] | min }} ;;
{% endif %}
channel_{{ group }}_{{ block }}:
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ADD LR2 LR2 {{ cr.row_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BNE LR8 LR13 channel_{{ group }}_{{ block }} ;;
{% else %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
{% endif %}
{% if [128, out0_d1 - group * 128] | min > 1 %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.work2 }} LR10 ;;
    {{ compute(cr.tail ~ '.L' if group == (out0_d1 + 127) // 128 - 1 else cr.active_full ~ '.L', 'SUB LR5 LR5 LR9 ; INC LR11 1 ; BLT.S LR11 LR15 pixel_' ~ group ~ '_' ~ block) }}
{% if (in0_d3 + 127) // 128 > 1 %}
    INC LR12 1 ;;
{% endif %}
{% endfor %}
    INC LR14 1 {% if (in0_d3 + 127) // 128 == 1 %}; INC LR12 1{% endif %} ; BLT.S LR14 LR1 row_{{ group }} ;;
{% endfor %}
    HALT ;;
{% endif %}
