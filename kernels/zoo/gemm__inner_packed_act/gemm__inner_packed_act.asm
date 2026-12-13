{# LR1 selects the spatial element in the packed row; LR2 selects its row
   within a channel. Each subsequent channel is one pitch farther away. #}
{% macro coeff_mac(src, acc, ctrl='') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; {{ acc }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 {{ ctrl }} ;;
{% endmacro %}
{% macro spatial_channel(last, split) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ coeff_mac('LR1', 'ACC.ADD') }}
    {% if last %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 LR1 ; INC LR1 1 ; BLT.S LR1 {{ cr.group_last }} packed_pixel ;;
    {% elif split %}
    {{ coeff_mac('LR1', 'ACC.ADD') }}
    {% endif %}
{% endmacro %}
{% if m == 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ; DEC LR5 1 ;;
single_channel:
    ADD LR4 LR15 {{ cr.group_last }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR4 LR15 ; SET LR3 CR0 ;;
    DEC LR4 1 ; DEC LR3 1 ;;
{% for chunk in range((k + 127) // 128) %}
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    SET LR6 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
{% set count = [128, k - chunk * 128] | min %}
{% if count > 1 %}
    DEC LR6 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 127 ; INC LR12 {{ count - 2 }} ;;
single_lane_{{ chunk }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR6 LR12 single_lane_{{ chunk }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 128 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.group }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR15 LR15 {{ cr.pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.tile_or_last }} single_channel ;;
    HALT ;;
{% elif compact %}
{# Bias in slot 2, packed coarse vectors in slots 0–1, stream in slot 3.
   R1 retains the first input channel throughout the pixel group. #}
{% macro cached_mac(idx, src, prefetch) %}
    MULT.RC.VE {{ idx }} {{ src }} 0 LR0 {{ cr.last }}.L {{ cr.qf_coeff }}.L ; ACC.ADD {% if prefetch %}; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR10 ; INC LR8 1 {% else %}; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} {% endif %} ;;
{% endmacro %}
{% macro cached_channel(channel, last) %}
    {% set resident = {0:'LR0', 4:'LR4', 6:'LR6'} %}
    {% set split = last or (channel % 2 == 0 and channel != 2 and (k != 16 or channel < 8)) %}
    {% if channel and channel != 1 and channel not in resident %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {% endif %}
    {{ cached_mac(resident.get(channel, 'LR10'), 'LR1' if channel else 'LR11', split or channel + 1 not in resident) }}
    {% if last %}
    MULT.RC.VE LR10 LR7 0 LR0 {{ cr.last }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 LR1 ; INC LR1 1 ; BLT.S LR1 {{ cr.group_last }} cached_pixel ;;
    {% elif split %}
    {{ cached_mac('LR10', 'LR1' if channel else 'LR11', channel + 1 not in resident) }}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; INC LR13 128 ;;
    INC LR4 80 ; INC LR6 160 ; ADD LR9 LR13 LR13 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR9 ; SET LR10 LR9 ;;
    LD.MULT.CYCLIC LR12 {{ cr.coeff }} LR0 ; SET LR12 CR1 ; DEC LR3 1 ; INC LR10 128 ;;
    LD.MULT.CYCLIC LR12 {{ cr.coeff }} LR13 ; INC LR12 1 ;;
cached_group:
    LD.MULT R1 LR2 {{ cr.in0 }} ; SET LR1 CR0 ; ADD LR14 LR2 {{ cr.pitch }} ;;
cached_pixel:
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.last }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 LR12 ; SET LR5 LR14 ; ADD LR11 LR1 LR13 ;;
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
    {{ spatial_channel(loop.last, channel < 7) }}
    {% endfor %}
    SET LR1 CR0 ; INC LR2 1 ; BLT.S LR3 {{ cr.tile_or_last }} packed_pixel ;;
    HALT ;;
{% else %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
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
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR7 1 ;;
    {{ coeff_mac('LR1', 'ACC.ADD', '; BLT.S LR7 ' ~ cr.k ~ ' channel') }}
    BLT.S LR6 {{ cr.tile_or_last }} store_full ;;
    {{ store(cr.last) }}
    INC LR4 1 ; INC LR1 1 ;;
    BLT.S LR4 {{ cr.m }} advance ;;
    HALT ;;
advance:
    BLT.S LR1 {{ cr.group }} spatial ;;
    SET LR1 CR0 ; INC LR2 1 ; BNE CR1 CR0 spatial ;;
store_full:
    {{ store(cr.full) }}
    INC LR6 1 ; BNE CR1 CR0 tile ;;
{% endif %}
