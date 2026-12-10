{% set act = act_out0 | default('identity') %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set qt = cr.full ~ '.H' %}
{% set ds = cr.valid ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SUB LR11 LR0 CR1 ; SET LR13 CR0 ; SET LR14 CR0 ;;
{% if inner == 16 and width % 8 == 0 %}
    # Only unsigned inputs can use the unsigned temporary format.
    BGE.S {{ qi }} LR15 direct ;;
    # Transpose eight already-multiplied pixels into an 8-by-8 tile.
    DEC LR10 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
tile:
    {% for p in range(8) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD2 LRD4 0 {% if p %}; ADDBI LRD4 1{% endif %}{% if p < 7 %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {% else %}; ACTIVATE.QUANTIZE identity {{ full }} {{ qt }} {{ cr.tile }} LR10 ; INC LR10 1 {% endif %} ;;
    {% endfor %}
    BEQ LR10 {{ cr.tile_last }} gather ;;
    ADDBI LRD4 -7 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; B tile ;;
gather:
    SET LR6 LR2 ; SET LR7 LR3 ; SET LR15 CR0 ;;
    INC LR15 7 ;;
tiled_plane:
    SUB LR1 LR0 CR1 ;;
tiled_row:
    SET LR4 LR2 ; SET LR5 LR3 ;;
    {% for p in range(width // 8) %}
    LD.MULT.CYCLIC LR1 {{ cr.tile }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qt }} ; ACC.RESHAPE LRD6 LRD4 0 {% if p %}; ADDBI LRD4 8{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR11 ; INC LR11 1 {% endif %} ;;
    {% endfor %}
    BLT.S LR1 {{ cr.tile_last }} tiled_row ;;
    ADDBI LRD6 8 ; INC LR13 1 ; BLT.S LR13 LR15 tiled_plane ;;
    SET LR14 LR13 ;;
{% endif %}
direct:
    # Read each channel's product into its destination lane directly.
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    ADDB LRD6 LR14 ;;
scale_block:
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
plane:
    SUB LR1 LR12 {{ cr.step }} ; SET LR10 CR0 ;;
row:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.step }} ;;
    {% if width > 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; INC LR15 1 ; ADD LR1 LR1 {{ cr.step }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% if width > 2 %}
pixel:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD8 1 ; INC LR15 1 ; ADD LR1 LR1 {{ cr.step }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR15 {{ cr.width_pair }}.H pixel ;;
    {% endif %}
    {% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 {% if width > 1 %}; ADDBI LRD8 1{% endif %} ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR11 ; INC LR11 1 ; ADD LR10 LR10 {{ cr.width_pair }}.L ; BLT.S LR10 {{ cr.last_row }} row ;;
    ADDBI LRD6 1 ; INC LR13 1 ; INC.MODP2 LR14 CR1 7 ; BEQ LR13 {{ cr.last_channel }} done ;;
    BNE LR14 CR0 plane ;;
    INC LR12 1 ; SET LR6 CR0 ; SET LR7 CR0 ; B scale_block ;;
done:
    HALT ;;
