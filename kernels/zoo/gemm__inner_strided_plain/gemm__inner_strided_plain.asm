{# Broadcast each feature scalar into a tile of output channels.  The
   view walks the flattened storage by M, rather than by one. #}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
{%- endmacro %}
{% if in0_d0 == 1 and out0_d0 == 1 and in0_d1 == out0_d1 and m == in0_d1 and k == in0_d2 and k % 128 == 0 and m >= 192 and m % 128 == 64 and n == out0_d2 and n <= 128 %}
{# A half-row feature stride has period two. For narrow outputs, one
   cyclic row supplies both weight vectors, at offsets 0 and 64. #}
{% macro paired_mac(slot, src, first=false) -%}
MULT.RC.VE {{ slot }} {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro even_feature(lane, step) %}
    {{ weight() }} ;;
    {{ mac(lane) }} ; ADD LR2 LR2 {{ step }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endmacro %}
{% macro features(even_lane, odd_lane, odd_step, even_step, tag) %}
{{ tag }}_row:
    SET LR4 CR0 ; SET LR2 LR8 ; SET LR6 CR0 ;;
{% if n <= 64 %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ paired_mac('LR0', 'CR1', true) }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ weight() }} ;;
{{ tag }}_pair:
    {{ paired_mac('LR0', even_lane) }} ; ADD LR2 LR2 {{ odd_step }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ paired_mac('LR13', odd_lane) }} ; ADD LR2 LR2 {{ even_step }} ; {{ weight() }} ; INC LR6 2 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR6 LR12 {{ tag }}_pair ;;
    {{ paired_mac('LR0', even_lane) }} ; ADD LR2 LR2 {{ odd_step }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ paired_mac('LR13', odd_lane) }} ;;
{% else %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ mac('CR1', first=true) }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{{ tag }}_pair:
    {{ even_feature(even_lane, odd_step) }}
    {{ weight() }} ; INC LR6 2 ;;
    {{ mac(odd_lane) }} ; ADD LR2 LR2 {{ even_step }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR6 LR12 {{ tag }}_pair ;;
    {{ even_feature(even_lane, odd_step) }}
    {{ weight() }} ;;
    {{ mac(odd_lane) }} ;;
{% endif %}
    {{ store(cr.tail) }} ; INC LR5 1 ; INC LR11 1 ;;
    BLT.S LR5 LR13 {{ tag }}_row ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR1 CR0 ;;
    SET LR12 {{ cr.k }} ; SET LR14 {{ cr.step_rows }} ; SET LR9 {{ cr.rows }} ;;
    DEC LR12 2 ; INC LR14 1 ; DEC LR1 1 ;;
    SET LR13 CR0 ;;
    INC LR13 64 ;;
half_block:
    SET LR5 CR0 ; SET LR11 LR13 ;;
    {{ features('LR5', 'LR11', cr.step_rows, 'LR14', 'low') }}
    SET LR5 CR0 ; SET LR11 LR13 ;;
    {{ features('LR11', 'LR5', 'LR14', cr.step_rows, 'high') }}
    ADD LR8 LR8 {{ cr.block_rows }} ; DEC LR9 127 ;;
    DEC LR9 1 ;;
    BGT.S LR9 LR13 half_block ;;
    {# M ends on a half block. The final 64 rows start in the low half. #}
    SET LR5 CR0 ; SET LR11 LR13 ;;
    {{ features('LR5', 'LR11', cr.step_rows, 'LR14', 'tail') }}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR9 {{ cr.rows }} ; DEC LR1 1 ;;
{% if in0_d2 > 128 and in0_d2 % 128 %}
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    INC LR14 1 ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR5 LR10 ; SET LR6 {{ cr.k }} ;;
    {{ weight() }} ;;
    {{ mac('CR1', first=true) }} ;;
feature:
    SET LR3 LR2 ; SET LR11 LR5 ; {{ weight() }} ;;
{% if in0_d2 > 128 and in0_d2 % 128 %}
locate_chunk:
    BLT.S LR11 LR14 load_scalar ;;
    SUB LR11 LR11 LR14 ; INC LR3 1 ; B locate_chunk ;;
load_scalar:
{% endif %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ mac('LR11') }} ; DEC LR6 1 ; BEQ LR6 CR1 tile_done ;;
    ADD LR2 LR2 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lane }} ;;
    BLT.S LR5 {{ cr.block }} feature ;;
    SUB LR5 LR5 {{ cr.block }} ; ADD LR2 LR2 {{ cr.block_rows }} ; B feature ;;
tile_done:
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; DEC LR9 1 ; BEQ LR9 CR1 done ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.block }} row ;;
    SET LR10 CR0 ; ADD LR8 LR8 {{ cr.block_rows }} ; B row ;;
done:
    HALT ;;
{% endif %}
