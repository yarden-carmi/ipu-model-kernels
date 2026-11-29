{% set width = in0_d2 %}
{% set input_chunks = (width + 127) // 128 %}
{% set blocks = (m + 127) // 128 %}
{% set first_blocks = blocks if blocks <= 256 else 256 %}
{% set tail = (m - 1) % 128 + 1 %}
{% set groups = (k + 15) // 16 %}
{% set activation = 'generic' if act_out0 == 'silu' else act_out0 %}
{% set segment = 16 if m % 16 == 0 and width % 16 == 0 else 8 %}
{% macro scatter8(advance, advance_source=advance, extra='') %}
    MULT.RC.VE LR7 CR1 0 LR6 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if advance %}; ADDBI LRD2 8{% endif %}{% if advance_source %}; INC LR7 8{% endif %}{{ extra }} ;;
{% endmacro %}

{# A flat span returns to the same input-lane phase after this many blocks.
   Schedule chunk crossings statically when the period fits the word budget. #}
{% set phase = namespace(blocks=0) %}
{% for period in range(1, 17) %}
    {% if not phase.blocks and period * 128 % width == 0 %}
        {% set phase.blocks = period %}
    {% endif %}
{% endfor %}
{% if m % 128 == 0 and phase.blocks and (blocks * k) % phase.blocks == 0 %}
    SET LR0 {{ cr.idx_lo }} ; SET LR1 {{ cr.idx_hi }} ; SET LR4 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR9 LR13 ;;
stage_period:
{% for block in range(phase.blocks) %}
    {% set block_offset = block * 128 %}
    SET LR2 {{ cr.idx_lo }} ; SET LR3 {{ cr.idx_hi }} {% if block_offset % width % 128 == 0 %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR6 ; SET LR7 CR0{% endif %} ;;
    {% for octet in range(16) %}
        {% set offset = (block_offset + octet * 8) % width %}
        {% if not loop.first and offset % 128 == 0 %}
            LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR6 ; SET LR7 CR0 ;;
        {% endif %}
        {% set crossing = ' ; ADD LR4 LR4 LR15' if offset + 8 == width else (' ; INC LR4 1' if offset % 128 == 120 else '') %}
        {% set store = ' ; ACTIVATE.QUANTIZE identity ' ~ cr.full ~ '.L ' ~ cr.qf_in0 ~ '.L ' ~ cr.stage ~ ' LR10' if loop.last else '' %}
        {{ scatter8(not loop.first, offset % 128 != 0, crossing ~ store) }}
        {% if offset + 8 == width %}
            BLT.S LR4 {{ cr.ir }} stage_row_{{ block }}_{{ octet }} ;;
            SUB LR4 LR4 {{ cr.ir }} ;;
            INC LR4 {{ input_chunks }} ;;
stage_row_{{ block }}_{{ octet }}:
        {% endif %}
    {% endfor %}
    INC LR10 1 ; DEC LR9 1 {% if loop.last %}; BNE LR9 CR1 stage_period{% endif %} ;;
{% endfor %}
{% else %}
{# Read consecutive spans of the flat NCHW view. The reshape indices are
   constant on the source side and advance by eight on the destination side. #}
    SET LR0 {{ cr.idx_lo }} ; SET LR1 {{ cr.idx_hi }} ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ; DEC LR12 {{ segment }} ;;
    INC LR13 128 ;;
stage_feature:
    SET LR9 CR0 ;;
    INC LR9 {{ first_blocks }} ;;
{% if blocks > 256 %}
    INC LR9 {{ blocks - 256 }} ;;
{% endif %}
stage_block:
    SET LR2 {{ cr.idx_lo }} ; SET LR3 {{ cr.idx_hi }} ; SET LR8 CR0 ; BEQ LR9 CR1 stage_tail ;;
    INC LR8 {{ 128 // segment }} ; B stage_segment ;;
stage_tail:
    INC LR8 {{ tail // segment }} ;;
stage_segment:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR6 ;;
stage_segment_loop:
    {% for half in range(segment // 8) %}
    {{ scatter8(half != 0) }}
    {% endfor %}
    ADDBI LRD2 8 ; INC LR7 8 ; INC LR5 {{ segment }} ; BEQ LR5 LR12 next_input_row ;;
    {% if width > 128 %}
    BEQ LR7 LR13 next_input_chunk ;;
    {% endif %}
segment_end:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR6 ; DEC LR8 1 ; BNE LR8 CR1 stage_segment_loop ;;
    BEQ LR9 CR1 store_stage_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.stage }} LR10 ; DEC LR9 1 ;;
    INC LR10 1 ; B stage_block ;;
store_stage_tail:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.stage }} LR10 ;;
    INC LR10 1 ; DEC LR11 1 ; BNE LR11 CR1 stage_feature ;;
    B stage_done ;;
{% if width > 128 %}
next_input_chunk:
    SET LR7 CR0 ; INC LR4 1 ; B segment_end ;;
{% endif %}
next_input_row:
    SET LR5 CR0 ; SET LR7 CR0 ; ADD LR4 LR4 LR15 ;;
    BLT.S LR4 {{ cr.ir }} segment_end ;;
    SUB LR4 LR4 {{ cr.ir }} ;;
    INC LR4 {{ input_chunks }} ; B segment_end ;;
stage_done:
{% endif %}

    SET LR9 CR0 ; SET LR0 CR0 ;;
{% if m % 128 == 0 and blocks >= 4 %}
{# Prime the copy pipeline, then stop prefetching before the final store. #}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; SET LR1 CR0 ; SET LR2 LR14 ;;
    DEC LR1 1 ; DEC LR2 2 ; BEQ LR14 CR1 copy_drain ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ; INC LR1 1 ; BLT.S LR9 LR2 copy ;;
copy_drain:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR9 1 ;;
{% else %}
copy:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail if blocks == 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
    BLT.S LR9 LR14 copy ;;
{% endif %}

{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ first_blocks }} ;;
{% if blocks > 256 %}
    INC LR15 {{ blocks - 256 }} ;;
{% endif %}
    ADD LR14 LR14 LR14 ; DEC LR9 1 ;;
    DEC LR14 1 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
{% macro advance(last, more) -%}
    {%- if not last or more %} ; ADD LR4 LR4 LR15 ; LD.MULT.CYCLIC LR4 {{ cr.stage }} LR0{% endif %}
{%- endmacro %}
{% macro group(count, more) %}
{# Hold the spatial vector across both products. The coarse MAC can load
   coefficients while the residual MAC prefetches the next spatial vector. #}
{% for tap in range(count) %}
{% set split = m % 128 != 0 or tap < (9 if blocks >= 4 else 12) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    {%- if loop.first %} ; SET LR6 CR0 ; INC LR5 1 ; LD.MULT R1 LR5 {{ cr.coeff }}{% else %} ; INC LR6 1{% endif %}
    {%- if loop.last and more and split %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }}{% endif %}
    {%- if not split %}{{ advance(loop.last, more) }}{% endif %} ;;
{% if split %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    {%- if loop.first %} ; SET LR7 LR13{% else %} ; INC LR7 1{% endif %}{{ advance(loop.last, more) }}{% if loop.last and more %} ; DEC LR8 1 ; BNE LR8 CR1 reduce_groups{% endif %} ;;
{% elif loop.last and more %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }} ; DEC LR8 1 ; BNE LR8 CR1 reduce_groups ;;
{% endif %}
{% endfor %}
{% endmacro %}
channel:
    SET LR11 CR0 ; SET LR12 LR15 ;;
block:
    LD.MULT R0 LR2 {{ cr.coeff }} ; SET LR4 LR11 ; SET LR5 LR2 ;;
    LD.MULT.CYCLIC LR4 {{ cr.stage }} LR0 ; SET LR8 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }} {% if groups > 1 %}; INC LR8 {{ groups - 1 }}{% endif %} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.coeff }} ; SET LR6 CR0 ;;
{% if groups > 1 %}
reduce_groups:
    {{ group(16, true) }}
{% endif %}
    {{ group((k - 1) % 16 + 1, false) }}
    DEC LR12 1 ; INC LR11 1 ; BNE LR12 CR1 full_block ;;
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    SET LR2 LR5 ; BLT.S LR9 LR14 next_channel ;;
    HALT ;;
full_block:
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; B block ;;
next_channel:
    INC LR2 1 ; B channel ;;
