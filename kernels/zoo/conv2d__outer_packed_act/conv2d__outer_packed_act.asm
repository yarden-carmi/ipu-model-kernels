{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = 128 // in0_d2 %}
{% set pitch = (in0_d3 + pack - 1) // pack %}
{% macro move(reg, delta) %}
{% if delta %}{{ 'INC' if delta > 0 else 'DEC' }} {{ reg }} {{ delta | abs }} ;;
{% endif %}
{% endmacro %}

{# Gather each pixel's channels once. LRD6's high byte selects the
   packed spatial lane, and LRD2's high byte selects the channel. #}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
gather_group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
gather_column:
    SET LR9 CR0 ;;
gather_pixel:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 LR10 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD2 7 {% if cin > 1 %}; INC LR4 {{ pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 {% endif %};;
{% if cin > 2 %}
    SET LR5 CR1 ;;
gather_channel:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD2 7 ; ADDBI LRD2 1 ; INC LR4 {{ pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.ends }}.H gather_channel ;;
{% endif %}
{% if cin > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD2 7 ; ADDBI LRD2 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.pixels }} LR12 ; INC LR12 1 ; ADDBI LRD6 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.image }}.L gather_pixel ;;
    BGE.S LR12 {{ cr.ends }}.L gather_done ;;
    INC LR11 1 ; BLT.S LR11 {{ cr.pack_and_tail }}.L gather_column ;;
    INC LR10 1 ; B gather_group ;;
gather_done:
    SET LR11 {{ cr.block }}.H ;;

{# A tap loads the pixel once and streams one coefficient vector per
   output channel. Fold rotates the vectors to match post-INC AGG. #}
{% macro tap(dy, dx, tag) %}
{% set residual = dy != dx or dy == 0 %}
{% if dx %}
    BEQ LR7 {{ 'CR0' if dx < 0 else cr.edge ~ '.H' }} skip_{{tag}} ;;
{% endif %}
    SET LR6 LR4 ; SET LR8 CR0 ;;
    {{ move('LR6', dx * in0_d2 + dy) }}
    LD.MULT.CYCLIC LR6 {{ cr.pixels }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ;;
channels_{{tag}}:
{% if residual %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR8 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ; BLT.S LR8 LR11 channels_{{tag}} ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.block }}.L channels_{{tag}} ;;
{% endif %}
{% if dx %}
    B next_{{tag}} ;;
skip_{{tag}}:
    ADD LR5 LR5 LR11 ;;
{% if residual %}ADD LR5 LR5 LR11 ;;{% endif %}
next_{{tag}}:
{% endif %}
{% endmacro %}

    SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
scanline:
    SET LR4 LR2 ; SET LR7 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR14 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% for dy in [-1, 0, 1] %}
{% set y = loop.index0 %}
{% if dy %}
    BEQ LR2 {{ 'CR0' if dy < 0 else cr.edge ~ '.L' }} skip_y{{y}} ;;
{% endif %}
{% for dx in [-1, 0, 1] %}
    {{ tap(dy, dx, y ~ '_' ~ loop.index0) }}
{% endfor %}
{% if dy %}
    B next_y{{y}} ;;
skip_y{{y}}:
    ADD LR5 LR5 LR13 ;;
next_y{{y}}:
{% endif %}
{% endfor %}
{% if cout % 128 %}
    BEQ LR14 {{ cr.pack_and_tail }}.H store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR14 1 ; BLT.S LR14 {{ cr.pack_and_tail }}.H block ;;
{% if cout % 128 %}
    B next_pixel ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
next_pixel:
{% endif %}
    INC LR7 {{ stride }} ; ADD LR4 LR4 LR15 ; BLT.S LR7 {{ cr.image }}.H pixel ;;
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.yend }} scanline ;;
    HALT ;;
