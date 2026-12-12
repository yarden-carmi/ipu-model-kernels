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
    MULT.EE LR0 {{ cr.unit }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM {{ slot }} {{ block }} ; DEC LR5 32 ; B {{ tag }}_coarse ;;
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
    INC LR4 32 ; SET LR10 CR0 ;;
    SET LR12 {{ cr.denom }} ;;
weight_pair:
    {{ weight('left', 'LR0', 'SUB LR5 LR12 LR10') }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR3 ; ADD LR6 LR3 LR12 ; INC LR6 1 ;;
    {{ weight('right', 'LR0', 'SET LR5 LR10') }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR6 ; ADD LR10 LR10 {{ cr.step }} ;;
reduce_weight:
    BLT.S LR10 {{ cr.denom }} next_weight ;;
    SUB LR10 LR10 {{ cr.denom }} ; B reduce_weight ;;
next_weight:
    INC LR3 1 ; BLT.S LR3 {{ cr.denom }} weight_pair ;;
    {# The last column lands exactly on the rightmost sample. #}
    {{ weight('last_left', 'LR0', 'SET LR5 ' ~ cr.denom) }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR3 ; ADD LR6 LR3 LR12 ; INC LR6 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.weights }} LR6 ;;

{# Scatter one lane of each real product, so no input transpose or
   intermediate quantization of input values is needed. A row is 64 pairs
   from one channel, and may span adjacent scanlines of that channel. #}
{% macro product(cyclic, extra='') %}
    MULT.RC.VE {{ cyclic }} LR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD4 LRD6 7 {{ extra }} ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR15 CR0 ; INC LR15 128 ;;
channel:
    SET LR1 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
scanline:
    SET LR3 CR1 ; SET LR9 CR0 ; SET LR10 CR0 ;;
column:
    LD.MULT R0 LR3 {{ cr.weights }} ; SET LR5 LR8 ; ADD LR14 LR3 {{ cr.denom }} ; INC LR14 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADDB LRD4 LR9 ; ADD LR13 LR9 {{ cr.input_lanes }}.L ;;
    {{ product('LR0', '; LD.MULT R0 LR14 ' ~ cr.weights) }}
    ADDBI LRD6 1 ; BNE LR10 CR0 right_neighbor ;;
    {# An exact coordinate has zero right weight, including the endpoint. #}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD4 LRD6 7 ; B pair_done ;;
right_neighbor:
    BLT.S LR13 {{ cr.input_lanes }}.H same_row ;;
    ADD LR13 LR1 CR1 ; SET LR5 LR8 ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR15 ;;
    {{ product('LR15') }}
    B pair_done ;;
same_row:
    ADDB LRD4 {{ cr.input_lanes }}.L ;;
    {{ product('LR0') }}
pair_done:
    INC LR11 1 ; ADDBI LRD6 1 ;;
    SET LR14 CR0 ;;
    INC LR14 196 ;;
    BEQ LR11 LR14 group_tail ;;
    SET LR14 CR0 ;;
    INC LR14 64 ;;
    BEQ LR11 LR14 full_row ;;
    INC LR14 64 ;;
    BEQ LR11 LR14 full_row ;;
    INC LR14 64 ;;
    BNE LR11 LR14 column_done ;;
full_row:
    ACTIVATE.QUANTIZE {{ activation }} {{ full }} {{ qo }} {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR2 1 ;;
    B column_done ;;
group_tail:
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.tail_block }}.L {{ qo }} {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR2 1 ;;
column_done:
    BLT.S {{ cr.denom }} LR3 scanline_done ;;
    INC LR3 1 ; ADD LR10 LR10 {{ cr.step }} ;;
advance_left:
    BLT.S LR10 {{ cr.denom }} column ;;
    SUB LR10 LR10 {{ cr.denom }} ; ADD LR9 LR9 {{ cr.input_lanes }}.L ;;
    BLT.S LR9 {{ cr.input_lanes }}.H advance_left ;;
    INC LR1 1 ; SET LR9 CR0 ; B advance_left ;;
scanline_done:
    INC LR1 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.in0_d2 }} scanline ;;
    ADDBI LRD8 1 ;;
    BNE LR8 {{ cr.channel_end }} channel ;;
    HALT ;;
