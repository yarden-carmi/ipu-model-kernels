{% set packed = in0_d3 <= 64 %}
{% set separate = packed and in0_d3 != 56 and in0_d3 != 64 %}
{% set op = 4 if out0_d2 <= 32 and out0_d3 % 4 == 0 else (2 if out0_d2 <= 64 and out0_d3 % 2 == 0 else 1) %}
{% set tiles = (in0_d3 + 127) // 128 %}
{# At width 56, shift the horizontal result two lanes right before decimation.
   The compact rows then start at 1 and 29, both legal cyclic offsets. #}
{% set bias = 1 if packed and out0_d3 == 28 else 0 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro tap(index, first=false, scale='CR1') -%}
MULT.RC.VE {{ index }} {{ scale }} 0 LR0 {{ ds }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro save(base, index) -%}
ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ base }} {{ index }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR1 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
{% if packed %}
    INC LR5 {{ bias + out0_d3 }} ; INC LR6 {{ bias }} ;;
    {% if bias %}DEC LR3 2 ; DEC LR4 2 ;;{% endif %}
{% else %}
    INC LR5 128 ; INC LR6 129 ; INC LR7 {{ tiles - 1 }} ;;
    DEC LR1 1 ;;
{% endif %}
    DEC LR2 1 ;;
{# Scale the intermediate up by a power of two so a decoded all-zero input
   row's tiny values survive the scratch round trips. Undo it in gather. #}
pool:
{% for tile in range(tiles) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% if not packed %}; INC LR1 1{% endif %} ;;
    {{ tap('LR3', true, cr.up) }} {% if not packed %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR5 ; INC LR7 1{% endif %} ;;
    {{ tap('LR4', false, cr.up) }} {% if separate %}; {{ save(cr.pooled, 'LR2') }} ; INC LR2 1 ; INC LR1 1{% elif packed %}; {{ save(cr.window, 'LR0') }}{% endif %} ;;
    {% if not separate %}
    {% if not packed %}
    {{ tap('LR5', false, cr.up) }} ;;
    {{ tap('LR6', false, cr.up) }} ; {{ save(cr.window, 'LR0') }} ;;
    {% endif %}
    LD.MULT R0 LR0 {{ cr.window }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.STRIDE 64 on off LR0 ; {{ save(cr.window, 'LR0') if packed else save(cr.pooled, 'LR2') }} {% if not packed %}; INC LR2 1{% endif %} ;;
    {% if packed %}
    LD.MULT.CYCLIC LR0 {{ cr.window }} LR0 ; INC LR1 1 ;;
    {{ tap('LR6', true) }} ;;
    {{ tap('LR5') }} ; {{ save(cr.pooled, 'LR2') }} ; INC LR2 1 ;;
    {% endif %}
    {% endif %}
{% endfor %}
    {% if not packed %}INC LR1 {{ tiles }} ; INC LR7 {{ tiles }} ;;{% endif %}
    BLT.S LR2 {{ cr.pool_rows }} pool ;;

{# Transpose each channel plane into height-lane rows. Adjacent output
   columns share the load, and land in distinct contiguous lane spans. #}
{% macro prefetched_row(tag, height, more, store_ds) %}
    {% for p in range(op) %}
    {% set src = 'LR8' if loop.first else ('LR4' if loop.last else 'LR1') %}
    MULT.EE {{ src }} {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR3 {{ cr.one }}.L
    {%- if loop.first %} ; SET LR3 LR6 {% if op > 2 %}; SET LR1 LR8{% endif %}
    {%- else %} ; INC LR3 {{ height }} {% if not loop.last %}; INC LR1 1{% endif %}{% endif %}
    {%- if loop.last %}
        {%- if more %} ; LD.MULT R0 LR10 {{ cr.pooled }} ; INC LR10 {{ tiles }} ; INC LR6 1 ; BLT.S LR6 LR14 y_{{ tag }}
        {%- else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1
        {%- endif %}
    {%- endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro gather(tag, height, store_ds) %}
    {% if not separate %}
    SET LR6 CR0 ; SET LR14 CR0 ; SET LR4 LR8 ; LD.MULT R0 LR10 {{ cr.pooled }} ;;
    {% if op > 1 or height > 1 %}
    {% if op > 1 %}INC LR4 {{ op - 1 }}{% endif %}{% if height > 1 %}{% if op > 1 %} ; {% endif %}INC LR14 {{ height - 2 }}{% endif %} ;;
    {% endif %}
    {% if height > 1 %}
y_{{ tag }}:
    {{ prefetched_row(tag, height, true, store_ds) }}
    {% endif %}
    {{ prefetched_row(tag, height, false, store_ds) }}
    INC LR10 {{ tiles }} ;;
    {% else %}
    SET LR6 CR0 ; SET LR14 CR0 ; DEC LR10 {{ tiles }} ;;
    INC LR14 {{ height - 1 }} ;;
y_{{ tag }}:
    LD.MULT R0 LR10 {{ cr.pooled }} ; INC LR10 {{ tiles }} ; SET LR1 LR8 ; SET LR3 LR6 ;;
    {% for p in range(op) %}
    MULT.EE LR1 {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR3 {{ cr.one }}.L {% if not loop.first %}; INC LR1 {{ 2 if separate else 1 }} ; INC LR3 {{ height }}{% endif %} {% if not separate and loop.last %}; INC LR6 1 ; BLT.S LR6 LR14 y_{{ tag }}{% endif %} ;;
    {% if separate %}
    SET LR4 LR1 ;;
    MULT.EE LR4 {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 {{ in0_d3 }} {% if loop.last %}; INC LR6 1 ; BLT.S LR6 LR14 y_{{ tag }}{% endif %} ;;
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    INC LR10 {{ tiles }} ;;
    {% endif %}
{% endmacro %}
    SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
channel:
{% for tile in range(tiles) %}
    SET LR8 CR0 ; SET LR12 CR0 ; SET LR11 LR7 ;;
    INC LR12 {{ (([64, out0_d3 - tile * 64] | min) - op) * (2 if separate else 1) }} ; INC LR11 {{ tile }} ;;
x_{{ tile }}:
    SET LR10 LR11 ; SET LR13 CR0 ;;
    {% if out0_d2 > 128 %}
    SET LR5 CR0 ;;
    INC LR5 {{ out0_d2 // 128 - 1 }} ;;
height_tile_{{ tile }}:
    {{ gather(tile ~ '_full', 128, cr.full) }}
    INC LR13 1 ; BLT.S LR13 LR5 height_tile_{{ tile }} ;;
    {% endif %}
    {% if out0_d2 % 128 %}
    {{ gather(tile ~ '_tail', out0_d2 % 128, cr.outds) }}
    {% elif out0_d2 == 128 %}
    {{ gather(tile ~ '_only', 128, cr.full) }}
    {% endif %}
    INC LR8 {{ op * (2 if separate else 1) }} ; BLT.S LR8 LR12 x_{{ tile }} ;;
{% endfor %}
    ADD LR7 LR7 {{ cr.plane }} ;;
    BLT.S LR7 {{ cr.total }} channel ;;
    HALT ;;
