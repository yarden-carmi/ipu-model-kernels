{# A pack contains 9 image rows, rounded up to whole hardware rows.
   LR15 counts valid elements left in this pack, LR7 bounds this row,
   and LR2 walks the physical rows within each channel. #}
{% macro row_begin(tag, pixel='LR3') %}
    SET LR15 {{ cr.group }} ; SET LR13 CR0 ;;
    INC LR13 128 ;;
{{ tag }}_row:
    SET LR7 {{ cr.m_last }} ; SET LR1 CR0 ;;
    SUB LR7 LR7 {{ pixel }} ;;
    BLT.S LR7 LR15 {{ tag }}_tail ;;
    SET LR7 LR15 ;;
{{ tag }}_tail:
    BLT.S LR7 LR13 {{ tag }}_bounded ;;
    SET LR7 LR13 ;;
{{ tag }}_bounded:
    DEC LR7 1 ;;
{% endmacro %}
{% macro row_end(tag, pixel='LR3') %}
    INC LR2 1 ; SUB LR15 LR15 LR13 ; BLT.S {{ pixel }} {{ cr.m_last }} {{ tag }}_next ;;
    HALT ;;
{{ tag }}_next:
    BLT.S CR0 LR15 {{ tag }}_row ;;
    SET LR15 {{ cr.group }} ; B {{ tag }}_row ;;
{% endmacro %}
{% macro coeff_mac(src, acc, ctrl='') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; {{ acc }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 {{ ctrl }} ;;
{% endmacro %}
{% macro spatial_channel(last, split) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ coeff_mac('LR1', 'ACC.ADD') }}
    {% if last %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR11 LR1 ; INC LR1 1 ; BLT.S LR1 LR7 packed_pixel ;;
    {% elif split %}
    {{ coeff_mac('LR1', 'ACC.ADD') }}
    {% endif %}
{% endmacro %}
{% if compact %}
{# Packed coarse vectors in slots 0–2, bias and other vectors stream in slot 3.
   R1 retains the first input channel throughout the pixel group. #}
{% macro cached_mac(idx, src, prefetch) %}
    MULT.RC.VE {{ idx }} {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD {% if prefetch %}; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR10 ; INC LR8 1 {% else %}; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} {% endif %} ;;
{% endmacro %}
{% macro cached_channel(channel, last) %}
    {% set resident = {0:'LR0', 4:'LR4', 6:'LR6', 8:'LR9'} if k > 9 else {0:'LR0', 4:'LR4', 6:'LR6'} %}
    {% set split = channel in resident or channel % 4 == 0 %}
    {% if channel and channel != 1 and channel not in resident %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {% endif %}
    {% if last %}
    {{ cached_mac('LR10', 'LR1', true) }}
    MULT.RC.VE LR10 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR10 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR11 LR1 ; INC LR1 1 ; BLT.S LR1 LR7 cached_pixel ;;
    {% else %}
    {{ cached_mac(resident.get(channel, 'LR10'), 'LR1' if channel else 'LR11', split or channel + 1 not in resident) }}
    {% if split %}
    {{ cached_mac('LR10', 'LR1' if channel else 'LR11', channel + 1 not in resident) }}
    {% endif %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; INC LR13 128 ;;
    INC LR4 80 ; INC LR6 160 ; INC LR9 128 ;;
    INC LR9 128 ; INC LR10 128 ;;
    INC LR10 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR10 ; INC LR10 128 ; SET LR12 CR1 ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR12 {{ cr.coeff }} LR0 ;;
    LD.MULT.CYCLIC LR12 {{ cr.coeff }} LR13 ; INC LR12 1 ;;
    LD.MULT.CYCLIC LR12 {{ cr.coeff }} LR9 ; INC LR12 1 ;;
    DEC LR9 16 ;;
    {{ row_begin('cached') }}
    LD.MULT R1 LR2 {{ cr.in0 }} ; ADD LR14 LR2 {{ cr.pitch }} ;;
cached_pixel:
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR8 LR12 ; SET LR5 LR14 ; ADD LR11 LR1 LR13 ;;
    {% for channel in range(k) %}
    {{ cached_channel(channel, loop.last) }}
    {% endfor %}
    {{ row_end('cached') }}
{% elif paired %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ; DEC LR3 1 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR9 ;;
    {{ row_begin('packed') }}
packed_pixel:
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; SET LR8 CR1 ; SUB LR5 LR2 {{ cr.pitch }} ;;
    {% for channel in range(k) %}
    {{ spatial_channel(loop.last, channel % 2 == 0 and channel != 2) }}
    {% endfor %}
    {{ row_end('packed') }}
{% else %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ; DEC LR4 1 ;;
    {{ row_begin('generic', 'LR4') }}
    B spatial ;;
spatial:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    SUB LR5 LR2 {{ cr.pitch }} ; SET LR10 CR0 ;;
    {{ coeff_mac('CR1', 'ACC.ADD.FIRST') }}
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR10 1 ;;
    {{ coeff_mac('LR1', 'ACC.ADD', '; BLT.S LR10 ' ~ cr.k ~ ' channel') }}
    BLT.S LR6 {{ cr.full_tiles }} store_full ;;
    {{ store(cr.last) }}
    INC LR4 1 ; INC LR1 1 ; BLT.S LR1 LR7 spatial ;;
    {{ row_end('generic', 'LR4') }}
store_full:
    {{ store(cr.full) }}
    INC LR6 1 ; BNE CR1 CR0 tile ;;
{% endif %}
