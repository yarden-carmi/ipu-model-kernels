{# A flat view index j maps to packed word (j % k)*in0_d1 + j//k.
   Track its row and lane separately: neither division nor a copy is needed. #}
{% set spatial = out0_d2 * out0_d3 %}
{% set rem = spatial % k %}
{% set tap0 = rem * in0_d1 + spatial // k %}
{% set tap1 = tap0 - k * in0_d1 + 1 %}
{% macro advance(row, lane, step, rowstep, tag) %}
    ADD {{ row }} {{ row }} {{ rowstep }} ; INC {{ lane }} {{ step % 128 }} ;;
    BLT.S {{ lane }} LR15 {{ tag }}_carry ;;
    INC {{ row }} 1 ; DEC {{ lane }} 128 ;;
{{ tag }}_carry:
{% endmacro %}
{% macro load() %}LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1{% endmacro %}
{% macro mac(src, first=false) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.sizes }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.sizes }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR1 LR13 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 {{ cr.pixels }} ;;
pixel:
    SET LR7 CR0 ; SET LR11 {{ cr.tiles }} ;;
    DEC LR7 1 ;;
tile:
    SET LR4 LR1 ; SET LR5 LR2 ; SET LR6 LR3 ;;
    SET LR10 {{ cr.k }} ; {{ load() }} ;;
    {{ mac('CR1', true) }} ; {{ load() }} ;;
    {{ mac('CR1') }} ; {{ load() }} ;;
tap:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for digit in range(4) %}
{% if digit < 3 %}
    {{ mac('LR5') }} ; {{ load() }} ;;
{% else %}
    {{ mac('LR5') }} ; DEC LR10 1 ; BEQ LR10 CR1 tile_end ;;
{% endif %}
{% endfor %}
{% if rem %}
    BGE.S LR6 LR14 tap_wrap ;;
{% for part in range((rem + 254) // 255) %}
    INC LR6 {{ [255, rem - part * 255] | min }} ;;
{% endfor %}
{% endif %}
    {{ advance('LR4', 'LR5', tap0, cr.tap_rows, 'tap_plain') }}
    {{ load() }} ; B tap ;;
{% if rem %}
tap_wrap:
    SUB LR6 LR6 LR14 ;;
    {{ advance('LR4', 'LR5', tap1, cr.tap_wrap_rows, 'tap_wrap') }}
    {{ load() }} ; B tap ;;
{% endif %}
tile_end:
    DEC LR11 1 ; BEQ LR11 CR1 last_tile ;;
    {{ store('L') }}
    B tile ;;
last_tile:
    {{ store('H') }}
    DEC LR9 1 ; BEQ LR9 CR1 batch_end ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.k }} pixel_wrap ;;
    {{ advance('LR1', 'LR2', in0_d1, cr.pixel_rows, 'pixel_plain') }}
    B pixel ;;
pixel_wrap:
    SET LR3 CR0 ;;
    {{ advance('LR1', 'LR2', 1 - (k-1)*in0_d1, cr.pixel_wrap_rows, 'pixel_wrap') }}
    B pixel ;;
batch_end:
    ADD LR13 LR13 {{ cr.batch_rows }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
