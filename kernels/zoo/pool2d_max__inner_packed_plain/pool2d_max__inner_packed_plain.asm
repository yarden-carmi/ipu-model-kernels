{% set packed = in0_d3 <= 64 %}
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
    {{ tap('LR4', false, cr.up) }} {% if packed %}; {{ save(cr.window, 'LR0') }}{% endif %} ;;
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
{% endfor %}
    {% if not packed %}INC LR1 {{ tiles }} ; INC LR7 {{ tiles }} ;;{% endif %}
    BLT.S LR2 {{ cr.pool_rows }} pool ;;

{# Gather a channel block for each spatial position, loading one row ahead. #}
{% macro gather(tag, count, store_ds) %}
    SET LR10 LR11 ; SET LR6 CR0 ;;
    LD.MULT R0 LR10 {{ cr.pooled }} ; DEC LR6 1 ;;
    {% if count > 1 %}
gather_{{ tag }}:
    MULT.EE LR8 {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR10 {{ cr.pooled }} ; ADD LR10 LR10 {{ cr.plane }} ; INC LR6 1 ; BLT.S LR6 {{ cr.channel_limit }}.{{ 'L' if count == 128 else 'H' }} gather_{{ tag }} ;;
    {% endif %}
    MULT.EE LR8 {{ cr.down }} 0 LR0 {{ ds }} {{ q }} ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; INC LR6 1 ;;
{% endmacro %}
    SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
spatial_row:
{% for tile in range(tiles) %}
    SET LR8 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ [64, out0_d3 - tile * 64] | min }} ;;
pixel_{{ tile }}:
    SET LR11 LR7 ; SET LR13 CR0 ;;
    {% if out0_d1 >= 128 %}
block_{{ tile }}:
    {{ gather(tile ~ '_full', 128, cr.full) }}
    ADD LR11 LR11 LR15 ; INC LR13 1 ;;
    BLT.S LR13 LR14 block_{{ tile }} ;;
    {% endif %}
    {% if out0_d1 % 128 %}{{ gather(tile ~ '_tail', out0_d1 % 128, cr.outds) }}{% endif %}
    INC LR8 1 ;;
    BLT.S LR8 LR12 pixel_{{ tile }} ;;
    INC LR7 1 ;;
{% endfor %}
    BLT.S LR7 {{ cr.plane }} spatial_row ;;
    HALT ;;
