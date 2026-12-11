{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.gather_ds ~ '.H' %}
{% set act = act_out0 | default('identity') %}
{% set butterfly = out0_d1 == 64 and out0_d3 <= 128 %}

{% macro vec(src, acc) -%}
    MULT.VE {{ src }} CR1 0 LR8 {{ full }} {{ q }} ; {{ acc }}
{%- endmacro %}

{# Radix-2 transpose. Pair adjacent rows, then route even and odd lanes to
   separate halves of the destination table. The paired row bit becomes
   the most significant lane bit. After six stages, the rows are channels. #}
{% macro exchange(stage, src, dst) %}
    SET LR5 CR0 ; SET LR6 CR1 ; SET LR7 CR0 ;;
    {% if stage == 5 %}
    SET LR7 LR1 ;;
    {% endif %}
    SET LR9 LR7 ; DEC LR7 1 ;;
    INC LR9 31 ; LD.MULT R0 LR5 {{ src }} ;;
exchange_{{ stage }}:
    {{ vec('LR8', 'ACC.STRIDE 64 on off LR8') }} ; INC LR7 1 ; LD.MULT R1 LR6 {{ src }} ;;
    {{ vec('LR10', 'ACC.STRIDE 64 on off LR11') }} ;
    {% if stage == 5 %}ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ dst }} LR7
    {% else %}ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ dst }} LR7{% endif %} ;;
    {{ vec('LR8', 'ACC.STRIDE 64 on_inv off LR8') }} ; INC LR9 1 ;;
    {{ vec('LR10', 'ACC.STRIDE 64 on_inv off LR11') }} ;
    {% if stage == 5 %}ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ dst }} LR9
    {% else %}ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ dst }} LR9{% endif %} ;
    INC LR5 2 ; INC LR6 2 ; LD.MULT R0 LR5 {{ src }} ; BLT.S LR5 LR12 exchange_{{ stage }} ;;
{% endmacro %}

{% macro gather(n, block) %}
    SET LR7 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR5 {{ cr.pooled }} ;;
    DEC LR7 1 ; INC LR9 {{ n }} ;;
    DEC LR9 2 ;;
gather_{{ block }}:
    MULT.EE LR4 CR1 0 LR8 {{ full }} {{ q }} ; AGG.SUM.FIRST LR7 {{ cr.gather_ds }}.L ;
    INC LR7 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.pooled }} ; BLT.S LR7 LR9 gather_{{ block }} ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full if n == 128 else tail }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 {{ out0_d2 }} ; INC LR14 {{ in0_d0 }} ;;
{% if butterfly %}
    SET LR10 CR0 ; SET LR11 CR1 ; SET LR12 CR0 ;;
    INC LR10 128 ; INC LR11 1 ; INC LR12 62 ;;
{% else %}
    DEC LR1 1 ;;
{% endif %}
batch:
    SET LR2 CR0 ;;
row:
    SET LR5 LR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    DEC LR7 1 ; INC LR15 {{ out0_d3 }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR15 2 ;;
pool:
    {{ vec('LR8', 'ACC.MAX.FIRST') }} ; ADD LR6 LR5 CR1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ vec('LR8', 'ACC.MAX') }} ; ADD LR6 LR5 {{ cr.row_step }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ vec('LR8', 'ACC.MAX') }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ vec('LR8', 'ACC.MAX') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR7 ;
    INC LR7 1 ; INC LR5 {{ stride }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR7 LR15 pool ;;
{% if butterfly %}
    {% if out0_d3 % 2 %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR7 ; INC LR7 1 ;;
    {% endif %}
    {# The upper half of each pooled row is unused for 64 channels.
       Pack adjacent spatial rows into the two lane halves. #}
    SET LR5 CR0 ; SET LR6 CR1 ; SET LR7 CR0 ;;
    SET LR15 CR0 ; DEC LR7 1 ; LD.MULT R0 LR5 {{ cr.pooled }} ;;
    INC LR15 {{ ((out0_d3 + 1) // 2) * 2 - 2 }} ;;
pack_pairs:
    {{ vec('LR8', 'ACC.STRIDE 64 off on LR8') }} ; INC LR7 1 ; LD.MULT R1 LR6 {{ cr.pooled }} ;;
    {{ vec('LR10', 'ACC.STRIDE 64 off on LR11') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.ping }} LR7 ;
    INC LR5 2 ; INC LR6 2 ; LD.MULT R0 LR5 {{ cr.pooled }} ; BLT.S LR5 LR15 pack_pairs ;;
    {% if out0_d3 <= 126 %}
    {# Feed the transpose's unused pairs from the last valid row. The
       final store masks these spatial lanes. #}
    DEC LR5 2 ; SET LR15 CR0 ; LD.MULT R0 LR5 {{ cr.pooled }} ;;
    INC LR15 62 ;;
tail_pairs:
    {{ vec('LR8', 'ACC.STRIDE 64 off on LR8') }} ;;
    {{ vec('LR8', 'ACC.STRIDE 64 off on LR11') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.ping }} LR7 ;
    INC LR7 1 ; BLT.S LR7 LR15 tail_pairs ;;
    {% endif %}
    {% for stage in range(6) %}
    {{ exchange(stage, cr.ping if stage % 2 == 0 else cr.pong, cr.out0 if stage == 5 else (cr.pong if stage % 2 == 0 else cr.ping)) }}
    {% endfor %}
    INC LR1 64 ;;
{% else %}
    SET LR4 CR0 ;;
channel:
    SET LR5 CR0 ;;
    {% for x in range(0, out0_d3, 128) %}
    {{ gather([128, out0_d3 - x] | min, x) }}
    {% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channel_end }} channel ;;
{% endif %}
    ADD LR0 LR0 {{ cr.y_step }} ; INC LR2 1 ;;
    BLT.S LR2 LR13 row ;;
    ADD LR0 LR0 {{ cr.input_fix }} ; INC LR3 1 ;;
    BLT.S LR3 LR14 batch ;;
    HALT ;;
