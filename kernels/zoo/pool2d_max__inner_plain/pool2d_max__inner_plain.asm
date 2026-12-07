{% set tiles = (in0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro tap(index, first=false, shifted=false) %}
    MULT.RC.VE {{ index }} CR1 0 {{ 'LR10' if shifted else 'LR5' }} {{ full }} {{ q }} ; ACC.MAX{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro pool(tile) %}
    {{ tap('LR5', true) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR7 ; INC LR1 1 ;;
    {{ tap('LR6', shifted=true) }} ;;
    {{ tap('LR7') }} ;;
    {{ tap('LR8', shifted=true) }} ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.{{ 'L' if tile + 1 == tiles else 'H' }} {{ q }} {{ cr.window }} {{ 'LR5' if tile == 0 else 'LR6' }}{% if tile + 1 < tiles %} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1{% else %} ; INC LR2 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR1 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; INC LR1 {{ tiles }} ;;
    SET LR10 CR0 ;;
    INC LR7 128 ; INC LR8 129 ; INC LR9 1 ;;
    DEC LR0 1 ; DEC LR1 1 ; DEC LR10 1 ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ;;
row:
{% for tile in range(tiles) %}
    {{ pool(tile) }}
{% endfor %}
    LD.MULT R0 LR5 {{ cr.window }} ; INC LR0 {{ tiles }} ; INC LR1 {{ tiles }} ;;
{% if tiles == 2 %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off LR5 ; LD.MULT R0 LR6 {{ cr.window }} ;;
{% endif %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR5' if tiles == 1 else 'LR9' }} ; ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ q }} {{ cr.compact }} LR2 ; BGE.S LR2 {{ cr.last }} repack ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; BEQ LR5 LR5 row ;;

{# Copy only live lanes from each compact pooled row. Split spans where a
   physical output row ends, and flush/pad at each channel boundary. #}
{% set plane = out0_d2 * out0_d3 %}
{% set act = act_out0 | default('identity') %}
{% set qo = cr.qf_out0 ~ '.L' %}
repack:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ; SET LR15 CR0 ; SET LR13 {{ cr.pack_info }}.L ;;
    SET LR14 CR0 ;;
    INC LR14 16 ;;
plane:
    SET LR3 CR0 ; SET LR8 CR0 ;;
source:
    SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.compact }} ;;
span:
    SUB LR10 LR13 LR2 ; SUB LR12 LR9 LR3 ;;
    BLT.S LR10 LR12 span_ready ;;
    SET LR10 LR12 ;;
span_ready:
    SET LR4 {{ cr.index_lo }} ; SET LR5 {{ cr.index_hi }} ; SET LR6 {{ cr.index_lo }} ;;
    SET LR7 {{ cr.index_hi }} ; SET LR11 CR0 ;;
    ADDB LRD4 LR2 ; ADDB LRD6 LR3 ; INC LR11 8 ;;
    ADD LR2 LR2 LR10 ; ADD LR3 LR3 LR10 ;;
{% if out0_d3 >= 8 %}
    BLT.S LR10 LR11 short_span ;;
{% for group in range(out0_d3 // 8) %}
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ; DEC LR10 8 {% if not loop.last %}; BLT.S LR10 LR14 groups_done{% endif %} ;;
{% endfor %}
groups_done:
    BEQ LR10 LR15 span_done ;;
    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
{% endif %}
short_span:
    SUB LR11 LR11 LR10 ;;
    SUB LR12 LR15 LR11 ;;
    ADDB LRD4 LR12 ; ADDB LRD6 LR12 ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 LR11 ;;
span_done:
    BLT.S LR3 LR9 not_full ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.H {{ qo }} {{ cr.out0 }} LR1 ; SET LR3 CR0 ;;
    INC LR1 1 ;;
not_full:
    BLT.S LR2 LR13 span ;;
    INC LR0 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.out0_d2 }} source ;;
{% if plane % 128 %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.valid }}.H {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
{% if (plane + 127) // 128 % 2 %}
    ACTIVATE.QUANTIZE identity {{ cr.pack_info }}.H {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
    BLT.S {{ cr.last }} LR0 finished ;;
    BEQ LR15 LR15 plane ;;
finished:
    HALT ;;
