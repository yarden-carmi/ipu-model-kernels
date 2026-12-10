{% if m > 1 %}
{% set w = in0_d3 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set stream_tail = pack == 2 and w == 56 %}
{% macro store(base, offset, ds, qf) -%}
ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ qf }}.L {{ base }} {{ offset }}
{%- endmacro %}
{% macro packed() %}
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR5 LR2 ; SET LR6 CR1 ; SET LR7 LR15 ;;
    MULT.EE LR7 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
    {% for c in range(k) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR6 1{% else %} ; {{ store(cr.out0, 'LR1', cr.tail, cr.qf_out0) }}{% if stream_tail %} ; INC LR1 2 ; INC LR2 1{% else %} ; INC LR1 1{% endif %}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% if pack > 1 and in0_d2 % pack == 0 and w >= 8 and k <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR9 CR0 ; SET LR15 CR0 ; SET LR14 {{ cr.pairs }} ;;
    INC LR15 128 ; DEC LR1 1 ; DEC LR4 1 ;;
{% if stream_tail %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR3 CR0 ;;
    INC LR12 19 ; INC LR13 18 ; DEC LR3 1 ;;
    DEC LR1 1 ;;
{% endif %}
out_channel:
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; SET LR2 CR0 ;;
    LD.MULT R1 LR4 {{ cr.coeff }} ; INC LR4 1{% if stream_tail %} ; SET LR11 CR0{% endif %} ;;
{% if stream_tail %}
    DEC LR11 1 ;;
{% endif %}
pair_row:
    {{ packed() }}
{% if stream_tail %}
    {# One scratch row per pair. Stream each aligned shift, reading the
       following row in the same word; the final pass stores odd rows. #}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.spatial_scratch }}.L {{ cr.tmp }} LR11 ; INC LR11 1 ; BLT.S LR2 LR14 pair_row ;;
    {% macro shift_word(shift, final, more, label) %}
    MULT.RC.VE {{ shift }} CR1 0 LR0 {{ f }} {{ cr.spatial_scratch }}.L ; ACC.ADD.FIRST ; {% if final %}{{ store(cr.out0, 'LR3', cr.tail, cr.qf_out0) }} ; INC LR3 2{% else %}ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.spatial_scratch }}.L {{ cr.tmp }} LR11 ; INC LR11 1{% endif %}{% if more %} ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ; INC LR10 1 ; BLT.S LR10 LR8 {{ label }}{% endif %} ;;
    {% endmacro %}
    {% for shift in ['LR12', 'LR12', 'LR13'] %}
    {% set label = 'tail_shift_' ~ loop.index %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR8 LR14 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ; DEC LR11 1 ; DEC LR8 2 ;;
    {% if in0_d2 > 2 %}
{{ label }}:
    {{ shift_word(shift, loop.last, true, label) }}
    {% endif %}
    {{ shift_word(shift, loop.last, false, label) }}
    {% endfor %}
{% else %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.spatial_scratch }}.L {{ cr.tmp }} LR0 ; SET LR12 {{ cr.src_lo }} ; SET LR13 {{ cr.src_hi }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR10 {{ cr.src_lo }} ; SET LR11 {{ cr.src_hi }} ;;
    {% for row in range(1, pack) %}
    {% set final_row = loop.last %}
    {% if not loop.first %}ADDBI LRD12 8 ; ADDBI LRD10 {{ 8 - w }} ;;{% endif %}
    {% for i in range((w + 7) // 8) %}
    {% set step = 8 if not loop.last else (w - 1) % 8 + 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ cr.spatial_scratch }}.L ; ACC.RESHAPE LRD12 LRD10 0{% if loop.first %}{% if row == 1 %} ; ADDBI LRD10 {{ -w }}{% endif %}{% else %} ; ADDBI LRD12 {{step}} ; ADDBI LRD10 {{step}}{% endif %}{% if loop.last %} ; {{ store(cr.out0, 'LR1', cr.tail, cr.qf_out0) }} ; INC LR1 1{% if final_row %} ; BLT.S LR2 LR14 pair_row{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{ cr.tile_or_last }} out_channel ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; INC LR10 128 ;;
    SET LR14 CR0 ; INC LR14 {{ in0_d2 - 1 }} ;;
out_channel:
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{ cr.coeff }} ; INC LR4 1 ; SET LR2 CR0 ; SET LR3 CR0 ;;
spatial_row:
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; SET LR5 LR2 ; SET LR6 CR1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {% for channel in range(k) %}
    MULT.RC.VE LR3 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR6 LR10 ;;
    MULT.RC.VE LR3 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 {{ in0_d3 }} ;;
    BLT.S LR3 {{ cr.src_hi }} no_row_advance ;;
    SET LR3 CR0 ; INC LR2 1 ;;
no_row_advance:
    INC LR8 1 ; BLT.S LR8 LR14 spatial_row ;;
    SET LR8 CR0 ; INC LR9 1 ; BLT.S LR9 {{ cr.tile_or_last }} out_channel ;;
    HALT ;;
{% endif %}
{% else %}
{# LR1 selects the spatial element in the packed row; LR2 selects its row
   within a channel. Each subsequent channel is one pitch farther away. #}
{% macro coeff_mac(src, acc, ctrl='') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ acc }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 {{ ctrl }} ;;
{% endmacro %}
{% macro spatial_channel(last, split) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ coeff_mac('LR1', 'ACC.ADD') }}
    {% if last %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 LR1 ; INC LR1 1 ; BLT.S LR1 {{ cr.group_last }} packed_pixel ;;
    {% elif split %}
    {{ coeff_mac('LR1', 'ACC.ADD') }}
    {% endif %}
{% endmacro %}
{% if compact %}
{# Bias in slot 2, packed coarse vectors in slots 0–1, stream in slot 3.
   R1 retains the first input channel throughout the pixel group. #}
{% macro cached_mac(idx, src, prefetch) %}
    MULT.RC.VE {{ idx }} {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD {% if prefetch %}; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR10 ; INC LR8 1 {% else %}; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} {% endif %} ;;
{% endmacro %}
{% macro cached_channel(channel, last) %}
    {% set resident = {0:'LR0', 4:'LR4', 6:'LR6'} %}
    {% set split = last or (channel % 2 == 0 and channel != 2) %}
    {% if channel and channel != 1 and channel not in resident %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {% endif %}
    {{ cached_mac(resident.get(channel, 'LR10'), 'LR1' if channel else 'LR11', split or channel + 1 not in resident) }}
    {% if last %}
    MULT.RC.VE LR10 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 LR1 ; INC LR1 1 ; BLT.S LR1 {{ cr.group_last }} cached_pixel ;;
    {% elif split %}
    {{ cached_mac('LR10', 'LR1' if channel else 'LR11', channel + 1 not in resident) }}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; INC LR13 128 ;;
    INC LR4 80 ; INC LR6 160 ; INC LR9 128 ;;
    INC LR9 128 ; INC LR10 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR9 ; INC LR10 128 ;;
    LD.MULT.CYCLIC LR12 {{ cr.coeff }} LR0 ; SET LR12 CR1 ; DEC LR3 1 ; INC LR10 128 ;;
    LD.MULT.CYCLIC LR12 {{ cr.coeff }} LR13 ; INC LR12 1 ;;
cached_group:
    LD.MULT R1 LR2 {{ cr.in0 }} ; SET LR1 CR0 ; ADD LR14 LR2 {{ cr.pitch }} ;;
cached_pixel:
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 LR12 ; SET LR5 LR14 ; ADD LR11 LR1 LR13 ;;
    {% for channel in range(k) %}
    {{ cached_channel(channel, loop.last) }}
    {% endfor %}
    INC LR2 1 ; BLT.S LR3 {{ cr.tile_or_last }} cached_group ;;
    HALT ;;
{% elif paired %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ; DEC LR3 1 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR9 ;;
packed_pixel:
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; SET LR8 CR1 ; SUB LR5 LR2 {{ cr.pitch }} ;;
    {% for channel in range(k) %}
    {{ spatial_channel(loop.last, channel < 15) }}
    {% endfor %}
    SET LR1 CR0 ; INC LR2 1 ; BLT.S LR3 {{ cr.tile_or_last }} packed_pixel ;;
    HALT ;;
{% else %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.full }}.H {{ cr.tmp }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ;;
spatial:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    SUB LR5 LR2 {{ cr.pitch }} ; SET LR7 CR0 ;;
    {{ coeff_mac('CR1', 'ACC.ADD.FIRST') }}
    {{ coeff_mac('CR1', 'ACC.ADD') }}
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR7 1 ;;
    {{ coeff_mac('LR1', 'ACC.ADD') }}
    {{ coeff_mac('LR1', 'ACC.ADD', '; BLT.S LR7 ' ~ cr.src_lo ~ ' channel') }}
    BLT.S LR6 {{ cr.tile_or_last }} store_full ;;
    {{ store(cr.tail) }}
    INC LR4 1 ; INC LR1 1 ;;
    B transpose ;;
advance:
    BLT.S LR1 {{ cr.src_hi }} spatial ;;
    SET LR1 CR0 ; INC LR2 1 ; BNE CR1 CR0 spatial ;;
store_full:
    {{ store(cr.full) }}
    INC LR6 1 ; BNE CR1 CR0 tile ;;
{% endif %}
transpose:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
    DEC LR3 1 ;;
    {% for i in range(n // 128) %}INC LR14 128 ;;{% endfor %}
    INC LR14 {{ (n - 1) % 128 }} ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
transpose_row:
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
transpose_lane:
    MULT.EE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.pairs }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR1 1 ;;
    BLT.S LR3 LR14 transpose_more ;;
    HALT ;;
transpose_more:
    BLT.S LR1 LR8 transpose_lane ;;
    SET LR1 CR0 ; INC LR2 1 ; B transpose_row ;;
{% endif %}
