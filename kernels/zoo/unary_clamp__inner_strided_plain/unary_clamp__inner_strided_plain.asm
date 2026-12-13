// Gather one spatial position into channel lanes, then clamp that row.
{% macro compute(ds, branch) %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST {% if out0_d1 == 1 %}; SET LR7 LR9{% endif %} ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; {{ branch }} ;;
{% endmacro %}
{% set tiled = out0_d1 % 128 == 0 and in0_d3 % 8 == 0 %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 {% if out0_d1 == 1 and in0_d3 <= 32 %}; SET LR7 CR0{% endif %} ;;
    LD.MULT R1 LR0 {{ cr.work }} ; DEC LR3 1 {% if out0_d1 > 1 and not tiled %}; SET LR13 CR1{% endif %} ;;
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
3:
    SET LR4 LR13 ; SET LR5 LR15 ; SET LR2 CR1 ; LD.MULT.CYCLIC LR2 {{ cr.work2 }} LR0 ;;
{% for _ in range(3) %}
    ADD LR4 LR4 LR4 ; ADD LR5 LR5 LR5 {% if loop.first %}; SET LR6 LR13{% elif loop.last %}; SET LR7 LR15{% endif %} ;;
{% endfor %}
    ADDBI LRD4 7 ;;
    ADDB LRD4 LR8 ;;
{% macro collect(first) %}
{% if not first %}4:{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.work2 }} LR0 {% if not first %}; ADDBI LRD6 8 ; BLT.S LR2 LR11 4b{% endif %} ;;
{% endmacro %}
    {{ collect(true) }}
    {{ collect(false) }}
    ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work2 }} LR10 ;;
    {{ compute(cr.active_full ~ '.L', 'INC LR8 1 ; BLT.S LR8 CR0 3b') }}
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
{% macro finish_clamp(set_second=false) %}
    {% set scratch_qf = cr.tail ~ '.H' if set_second else cr.qf_in0 ~ '.L' %}
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ scratch_qf }} {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ scratch_qf }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ scratch_qf }} {{ cr.work2 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work2 }} {% if set_second %}; INC LR11 8{% endif %} ;;
{% endmacro %}
{% macro scatter(index, next_row='', packed=false) %}
    {% for pixel in range(in0_d3) %}
    MULT.EE {{ index }} {{ cr.row_step }} 0 LR0 {{ cr.active_full }}.H {{ cr.tail ~ '.H' if packed else cr.qf_in0 ~ '.L' }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if not loop.first %}; INC {{ index }} 1{% endif %} {% if loop.last %}{{ next_row }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% set input_rows = in0_d0 * in0_d1 * in0_d2 %}
{% set paired = in0_d3 <= 8 and input_rows >= 2 %}
{% set quadrupled = in0_d3 <= 8 and input_rows >= 4 and input_rows % 4 == 0 %}
{% set prefetch = '; INC LR12 1 ; LD.MULT.CYCLIC LR12 ' ~ cr.in0 ~ ' LR0' %}
    {% if quadrupled %}
    SET LR4 LR13 ; SET LR5 LR15 ; DEC LR1 1 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
quad_rows:
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; SET LR6 LR13 ; SET LR7 LR15 {{ prefetch }} ;;
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 8 {{ prefetch }} ;;
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 8 {{ prefetch }} ;;
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 8 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    {{ finish_clamp(true) }}
    {{ scatter('LR8', packed=true) }}
    {{ scatter('LR11', packed=true) }}
    SET LR8 CR0 ; SET LR11 CR0 ;;
    INC LR8 16 ; INC LR11 24 ;;
    {{ scatter('LR8', packed=true) }}
    {{ scatter('LR11', prefetch ~ ' ; BLT.S LR12 LR1 quad_rows', packed=true) }}
    HALT ;;
    {% elif paired %}
    SET LR4 LR13 ; SET LR5 LR15 ; DEC LR1 1 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
pair_rows:
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; SET LR6 LR13 ; SET LR7 LR15 {{ prefetch }} ;;
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 8 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    {% endif %}
    {% macro single_row(loop_rows) %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
    {{ finish_clamp() }}
    {{ scatter('LR8', prefetch ~ ' ; BLT.S LR12 LR1 single_row' if loop_rows else '') }}
    {% endmacro %}
    {% if quadrupled %}
    {# The four-row loop above already completes the tensor. #}
    {% elif paired %}
    {{ finish_clamp(true) }}
    {{ scatter('LR8', packed=true) }}
    {{ scatter('LR11', prefetch ~ ' ; BLT.S LR12 LR1 pair_rows', packed=true) }}
    {% if input_rows % 2 %}
    {{ single_row(false) }}
    {% endif %}
    {% else %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
single_row:
    {{ single_row(true) }}
    {% endif %}
    HALT ;;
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
