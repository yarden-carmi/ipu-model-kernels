{# Broadcast each feature scalar into a tile of output channels.  The
   view walks the flattened storage by M, rather than by one. #}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
{%- endmacro %}
{% if in0_d0 == 1 and in0_d1 == 32 and in0_d2 == k and out0_d0 == 1 and out0_d1 == 8 and out0_d2 == 32 and n == 8 * out0_d3 and n % 128 == 0 and out0_d3 <= 508 and k % 128 == 0 and k <= 3968 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 {{ cr.tiles }} ; SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR7 8 ; SET LR11 CR0 ;;
    {% for i in range(5) %} ADD LR9 LR9 LR9 ;; {% endfor %}
    DEC LR1 1 ;;
packed_row:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR2 LR12 ;;
    SET LR10 CR0 ;;
    INC LR10 32 ;;
packed_lane:
    SET LR3 LR8 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
    {% for i in range(k // 128) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; INC LR2 1{% if not loop.last %} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }}{% endif %} ;;
    {% endfor %}
    INC LR5 1 ; INC LR6 1 ; INC LR8 {{ k // 128 + 1 }} ;;
    {% for i in range(k // 128) %} DEC LR2 1 ;; {% endfor %}
    BLT.S LR6 LR7 packed_lane ;;
    SET LR6 CR0 ; INC LR2 {{ k // 128 }} ;;
    BNE LR5 LR10 packed_continue ;;
    SET LR2 LR12 ; INC LR10 32 ;;
packed_continue:
    BLT.S LR5 {{ cr.block }} packed_lane ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; DEC LR9 1 ; INC LR11 1 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ out0_d3 // 4 }} ;;
    BLT.S LR11 LR10 packed_more ;;
    SET LR11 CR0 ; SET LR8 CR0 ; INC LR12 {{ 4 * (k // 128) }} ;;
packed_more:
    BNE LR9 CR0 packed_row ;;
    HALT ;;
{% elif in0_d0 == 1 and out0_d0 == 1 and in0_d1 == out0_d1 and m == in0_d1 and k == in0_d2 and k % 128 == 0 and m >= 192 and m % 128 == 64 and n == out0_d2 and n <= 128 %}
{# A half-row feature stride has period two. Process the two phases
   explicitly, overlapping each MAC with the next operand load. #}
{% macro even_feature(lane, step) %}
    {{ weight() }} ;;
    {{ mac(lane) }} ; ADD LR2 LR2 {{ step }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endmacro %}
{% macro features(even_lane, odd_lane, odd_step, even_step, tag) %}
{{ tag }}_row:
    SET LR4 CR0 ; SET LR2 LR8 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ mac('CR1', first=true) }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{{ tag }}_pair:
    {{ even_feature(even_lane, odd_step) }}
    {{ weight() }} ; INC LR6 2 ;;
    {{ mac(odd_lane) }} ; ADD LR2 LR2 {{ even_step }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR6 LR12 {{ tag }}_pair ;;
    {{ even_feature(even_lane, odd_step) }}
    {{ weight() }} ;;
    {{ mac(odd_lane) }} ;;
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
    SET LR10 CR0 ; SET LR9 {{ cr.rows }} ; SET LR13 CR0 ;;
{% if in0_d2 > 128 and in0_d2 % 128 %}
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    INC LR14 1 ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ; SET LR1 LR13 ;;
    DEC LR1 1 ; INC LR13 4 ;;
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
    ADD LR8 LR8 {{ cr.block_rows }} ; B row ;;
done:
    HALT ;;
{% endif %}
