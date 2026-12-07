{% set tiles = (in0_d3 + 127) // 128 %}
{% set packed = false %}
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
    SET LR8 CR0 ; SET LR9 CR1 {% if not packed %}; INC LR1 {{ tiles }}{% endif %} ;;
    SET LR10 CR0 ;;
    INC LR7 {{ in0_d3 if packed else 128 }} ; INC LR8 {{ in0_d3 + 1 if packed else 129 }} ; INC LR9 1 ;;
    DEC LR0 1 ; DEC LR1 1 ; DEC LR10 1 ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
row:
{% for tile in range(tiles) %}
    {{ pool(tile) }}
{% endfor %}
    LD.MULT R0 LR5 {{ cr.window }} {% if not packed %}; INC LR0 {{ tiles }} ; INC LR1 {{ tiles }}{% endif %} ;;
{% if tiles == 2 %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off LR5 ; LD.MULT R0 LR6 {{ cr.window }} ;;
{% endif %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR5' if tiles == 1 else 'LR9' }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; BLT.S LR2 {{ cr.penultimate }} row ;;
{% endif %}
{% for tile in range(tiles) %}
    {{ pool(tile) }}
{% endfor %}
    LD.MULT R0 LR5 {{ cr.window }} ; INC LR0 {{ tiles }} ; INC LR1 {{ tiles }} ;;
{% if tiles == 2 %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off LR5 ; LD.MULT R0 LR6 {{ cr.window }} ;;
{% endif %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR5' if tiles == 1 else 'LR9' }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;

{# Copy only live lanes from each compact pooled row. Split spans where a
   physical output row ends, and flush/pad at each channel boundary. #}
{% set plane = out0_d2 * out0_d3 %}
{% set act = act_out0 | default('identity') %}
{% set qo = cr.qf_out0 ~ '.L' %}
repack:
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 2 ;;
plane:
    SET LR3 CR0 ;;
pair:
    SET LR6 CR0 ; SET LR5 CR0 ;;
column:
    SET LR1 LR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR1 {{ cr.compact }} ;;
    SET LR11 CR0 ;;
    ADDB LRD8 LR3 ; ADDB LRD10 LR5 ;;
element:
    MULT.VE LR12 CR1 0 LR12 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 7 ; LD.MULT R0 LR1 {{ cr.compact }} ; INC LR1 1 ; INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR5 LR13 not_full ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.H {{ qo }} {{ cr.out0 }} LR2 ; SET LR5 CR0 ;;
    INC LR2 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; DEC LR11 1 ;;
not_full:
    ADDBI LRD10 1 ;;
    BLT.S LR4 {{ cr.out0_d2 }} element ;;
    INC LR3 1 ; INC LR6 1 ;;
    BGE.S LR3 {{ cr.index_lo }} odd_end ;;
    BLT.S LR6 LR14 column ;;
    BEQ LR5 LR12 next_pair ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.valid }}.H {{ qo }} {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
next_pair:
    BEQ LR12 LR12 pair ;;
odd_end:
    BEQ LR5 LR12 next_plane ;;
    {% if out0_d3 % 2 %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.pack_info }}.H {{ qo }} {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    {% else %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.valid }}.H {{ qo }} {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    {% endif %}
next_plane:
    ADD LR0 LR0 {{ cr.out0_d2 }} ;;
    BGE.S {{ cr.last }} LR0 plane ;;
finished:
    HALT ;;
