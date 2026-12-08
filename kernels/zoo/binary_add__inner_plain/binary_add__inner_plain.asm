# Transpose one 128 x 128 tile of in1. Each scratch row holds an 8 x 8
# microtile: eight consecutive y lanes from each of eight columns spaced
# 16 apart. The second pass gathers a full x row, then adds in0 directly.
{% macro reset_map(lo, hi) %}
    SET {{ hi }} {{ cr.map_lo }} ;;
    ADDBI {{ lo | replace('LR', 'LRD') }} 4 ;;
    SET {{ lo }} {{ cr.map_lo }} ;;
{% endmacro %}
{% macro unpack_row(last) %}
{% for g in range(16) %}
    MULT.VE LR0 {{ cr.unpack_scale }} 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 0 {% if g %}; ADDBI LRD4 1{% endif %} {% if g < 15 %}; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tile }}{% else %}; SET LR9 LR11 ; ADD LR10 LR10 {{ cr.chunks }} ; LD.MULT R0 LR10 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 {% if not last %}; LD.MULT R0 LR9 {{ cr.tile }} ; ADDBI LRD4 -15 ; ADDBI LRD2 1{% else %}; INC LR11 16{% endif %} ;;
{% endmacro %}

    SET LR13 {{ cr.blocks }} ; INC LR1 255 ;;
{% for shift in range(4) %}
    ADD LR13 LR13 LR13 ;;
{% endfor %}
tile:
    SET LR9 CR0 ; SET LR11 CR0 ;;
    {{ reset_map('LR2', 'LR3') }}
    {{ reset_map('LR4', 'LR5') }}
pack_strip:
    SET LR10 LR7 ; INC LR11 15 ;;
pack_group:
    SET LR6 LR10 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
{% for x in range(8) %}
    MULT.VE LR0 {{ cr.pack_scale }} 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 0 {% if x %}; ADDBI LRD4 8{% endif %} {% if x < 7 %}; ADD LR6 LR6 LR13 ; LD.MULT R0 LR6 {{ cr.in1 }}{% else %}; ACTIVATE.QUANTIZE identity CR15.H {{ cr.qf_in1 }}.L {{ cr.tile }} LR9{% endif %} ;;
{% endfor %}
    INC LR9 1 ; ADD LR10 LR10 {{ cr.blocks }} ; ADDBI LRD4 -56 ; BLT.S LR9 LR11 pack_group ;;
    INC LR11 1 ; ADDBI LRD2 8 ; BLT.S LR11 LR1 pack_strip ;;

    SET LR11 CR0 ; SUB LR10 LR8 {{ cr.chunks }} ;;
unpack_strip:
    {{ reset_map('LR2', 'LR3') }}
    {{ reset_map('LR4', 'LR5') }}
{% for shift in range(4) %}
    ADD LR4 LR4 LR4 ; ADD LR5 LR5 LR5 {% if shift == 3 %}; SET LR9 LR11 ; LD.MULT R0 LR9 {{ cr.tile }}{% endif %} ;;
{% endfor %}
{% for shift in range(3) %}
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
{% endfor %}
{% for y in range(8) %}
    {{ unpack_row(y == 7) }}
{% endfor %}
    BLT.S LR11 LR1 unpack_strip ;;
    ADD LR10 LR10 {{ cr.chunks }} ;;

# LR7 and LR8 are the input/output offsets for this tile. Visit channel
# chunks first, then the 128-row blocks, then the batch.
    ADD LR6 LR13 LR13 ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
    INC LR14 1 ; ADD LR7 LR7 LR6 ; INC LR8 1 ;;
    BLT.S LR14 {{ cr.chunks }} tile ;;
    DEC LR14 1 ;;
    SUB LR8 LR10 LR14 ;;
    SET LR14 CR0 ;;
    BEQ LR8 {{ cr.rows }} finished ; INC LR15 1 ; INC LR12 1 ;;
    BLT.S LR15 {{ cr.blocks }} next_tile ;;
    DEC LR15 1 ;;
    SUB LR12 LR7 LR15 ; SET LR15 CR0 ;;
next_tile:
    SET LR7 LR12 ; B tile ;;
finished:
    HALT ;;
