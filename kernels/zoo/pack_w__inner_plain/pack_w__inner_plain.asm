{# Keep the seed's AGG-based weight generation, now using the exact integer
   align-corners remainder for each column. Give each weight its own scale
   so that small fractions near a sample boundary retain full precision. #}
{% set full = cr.full_one ~ '.L' %}
{% set one = cr.full_one ~ '.H' %}
{% set block = cr.tail_block ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set activation = act_out0 | default('identity') %}
{% macro weight(tag, slot, numerator) %}
    {{ numerator }} ; MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST {{ slot }} {{ one }} ;;
{{ tag }}_coarse:
    BLT.S LR5 LR4 {{ tag }}_fine ;;
    MULT.EE LR0 {{ cr.unit }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM {{ slot }} {{ block }} ; DEC LR5 16 ; B {{ tag }}_coarse ;;
{{ tag }}_fine:
    BEQ LR5 CR0 {{ tag }}_done ;;
    MULT.EE LR0 {{ cr.unit }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM {{ slot }} {{ one }} ; DEC LR5 1 ; BNE LR5 CR1 {{ tag }}_fine ;;
{{ tag }}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;;
    {% if i != 4 %}INC LR1 1 ;;{% endif %}
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.weights }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.weights }} ; SET LR3 CR1 ; SET LR4 CR0 ;;
    INC LR4 16 ; SET LR10 CR0 ;;
    SET LR12 {{ cr.denom }} ;;
weight_pair:
    {{ weight('left', 'LR0', 'SUB LR5 LR12 LR10') }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR3 ; ADD LR6 LR3 LR12 ;;
    INC LR6 1 ;;
    {{ weight('right', 'LR0', 'SET LR5 LR10') }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR6 ; ADD LR10 LR10 {{ cr.step }} ;;
reduce_weight:
    BLT.S LR10 {{ cr.denom }} next_weight ;;
    SUB LR10 LR10 {{ cr.denom }} ; B reduce_weight ;;
next_weight:
    INC LR3 1 ; BLT.S LR3 {{ cr.denom }} weight_pair ;;
    {# The last column lands exactly on the rightmost sample. #}
    {{ weight('last_left', 'LR0', 'SET LR5 ' ~ cr.denom) }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR3 ; ADD LR6 LR3 LR12 ;;
    INC LR6 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR6 ;;

{# Scatter directly from the input rows. Each group contains six full
   rows of pairs and one 16-lane tail, without crossing channels. #}
{% macro product(cyclic, extra='') %}
    MULT.RC.VE {{ cyclic }} LR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD4 LRD6 7 {{ extra }} ;;
{% endmacro %}
{% macro store_row(mask) %}
    ACTIVATE.QUANTIZE {{ activation }} {{ mask }} {{ qo }} {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
channel:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR8 CR0 ;;
    INC LR8 6 ;;
    SET LR12 CR0 ;;
scanline:
    SET LR3 CR1 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d3 > 128 %}
    ADD LR13 LR1 CR1 ; SET LR15 {{ cr.row_pairs }}.H ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR15 ;;
{% endif %}
    SET LR15 CR0 ;;
column:
    LD.MULT R0 LR3 {{ cr.weights }} ; ADD LR14 LR3 {{ cr.denom }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR9 ; ADD LR13 LR9 CR1 ; INC LR14 1 ;;
    {{ product('LR15', '; LD.MULT R0 LR14 ' ~ cr.weights) }}
    ADDBI LRD6 1 ; BNE LR10 CR0 right_neighbor ;;
    {# An exact coordinate has zero right weight, including the endpoint. #}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD4 LRD6 7 ; B pair_done ;;
right_neighbor:
{% if in0_d3 > 128 %}
    BEQ LR13 {{ cr.row_pairs }}.H cross_slot ;;
{% endif %}
    ADDBI LRD4 1 ;;
    {{ product('LR15') }}
{% if in0_d3 > 128 %}
    B pair_done ;;
cross_slot:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 {{ cr.row_pairs }}.H ;;
    {{ product('LR13') }}
{% endif %}
pair_done:
    INC LR11 1 ; ADDBI LRD6 1 ;;
    BEQ LR8 CR0 group_tail ;;
    BNE LR11 {{ cr.row_pairs }}.L column_done ;;
    {{ store_row(full) }}
    DEC LR8 1 ; B column_done ;;
group_tail:
    SET LR13 CR0 ;;
    INC LR13 8 ;;
    BNE LR11 LR13 column_done ;;
    {{ store_row(block) }}
    INC LR8 6 ;;
column_done:
    BLT.S {{ cr.denom }} LR3 scanline_done ;;
    INC LR3 1 ; ADD LR10 LR10 {{ cr.step }} ;;
advance_left:
    BLT.S LR10 {{ cr.denom }} column ;;
    SUB LR10 LR10 {{ cr.denom }} ; INC LR9 1 ;;
{% if in0_d3 > 128 %}
    BLT.S LR9 {{ cr.row_pairs }}.H advance_left ;;
    SET LR9 CR0 ; SET LR15 {{ cr.row_pairs }}.H ;;
{% endif %}
    B advance_left ;;
scanline_done:
    ADD LR1 LR1 {{ cr.height_stride }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.height_rewind }}.L scanline ;;
{% if out0_d2 % 392 % 64 %}
    {{ store_row(cr.tail_block ~ '.L') }}
{% endif %}
{% set remainder = out0_d2 % 392 %}
{% if remainder and remainder <= 384 %}
    SET LR3 CR0 ;;
    INC LR3 {{ 7 - (remainder + 63) // 64 }} ;;
pad_group:
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    {{ store_row(one) }}
    DEC LR3 1 ; BNE LR3 CR1 pad_group ;;
{% endif %}
    {# Return to height zero, at the next channel's first width row. #}
    ADD LR1 LR1 {{ cr.height_rewind }}.H ;;
    BLT.S LR1 {{ cr.height_stride }} channel ;;
    HALT ;;
