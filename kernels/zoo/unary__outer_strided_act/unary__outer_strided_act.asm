{% macro transpose_pixel(tile, i) %}
    MULT.VE LR0 {{ cr.tile_up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; ADD LR6 LR6 {{ cr.chunks }}.L
    {%- if i != 0 %} ; ADDBI LRD4 1{% endif %}
    {%- if i == 0 and tile != 0 %} ; ADDBI LRD4 -7 ; INC LR7 1{% endif %}
    {%- if i < 7 or tile < 15 %} ; LD.MULT R0 LR6 {{ cr.in0 }}{% else %} ; LD.MULT R0 LR0 {{ cr.tiles }}{% endif %}
    {%- if i == 7 %} ; ACTIVATE.QUANTIZE identity {{ cr.active }}.H {{ cr.qf_out0 }}.L {{ cr.tiles }} LR7{% endif %} ;;
{% endmacro %}
{% macro join_tile(i, subsequent) %}
    MULT.VE LR0 {{ cr.tile_down }} 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD2 LRD4 0
    {%- if i != 0 %} ; ADDBI LRD4 8{% endif %}
    {%- if i == 0 and subsequent %} ; ADDBI LRD2 8 ; ADDBI LRD4 -120{% endif %}
    {%- if i == 1 and subsequent %} ; ADD LR10 LR10 {{ cr.chunks }}.H{% endif %}
    {%- if i == 0 %} ; SET LR7 CR1{% elif i < 15 %} ; INC LR7 1{% endif %}
    {%- if i < 15 %} ; LD.MULT R0 LR7 {{ cr.tiles }}{% else %} ; LD.MULT R0 LR0 {{ cr.tiles }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 8{% if subsequent %} ; BLT.S LR6 {{ cr.batch_and_tile }}.H join_channel{% endif %}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
batch:
    SET LR9 LR15 ; SET LR13 CR0 ;;
channel_group:
    SET LR8 LR9 ; SET LR12 CR1 ;;
pixel_chunk:
    SET LR6 LR8 ; SET LR7 LR13 ;;
    INC.MODP2 LR7 LR0 7 ; SET LR2 {{ cr.linear_lo }} ; SET LR3 {{ cr.linear_hi }} ;;
    ADDB LRD2 LR7 ;;
    SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR4 {{ cr.stride_lo }} ; SET LR5 {{ cr.stride_hi }} ;;
{% for tile in range(16) %}
{% for i in range(8) %}{{ transpose_pixel(tile, i) }}{% endfor %}
{% endfor %}
    SET LR8 LR6 ; SET LR6 CR0 ; SET LR10 LR11 ;;
    SET LR2 {{ cr.linear_lo }} ; SET LR3 {{ cr.linear_hi }} ; SET LR4 {{ cr.linear_lo }} ;;
    SET LR5 {{ cr.linear_hi }} ;;
{% for i in range(16) %}{{ join_tile(i, false) }}{% endfor %}
join_channel:
{% for i in range(16) %}{{ join_tile(i, true) }}{% endfor %}
    ADD LR10 LR10 {{ cr.chunks }}.H ; INC LR11 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.chunks }}.H pixel_chunk ;;
    SUB LR11 LR10 LR12 ;;
    INC LR11 2 ; INC LR13 8 ; BGE.S LR13 LR1 next_batch ;;
    SET LR6 LR13 ;;
    INC.MODP2 LR6 LR0 7 ;;
    BNE LR6 CR0 channel_group ;;
    INC LR9 1 ; BEQ LR0 CR0 channel_group ;;
next_batch:
    SUB LR8 LR8 LR9 ;;
    ADD LR15 LR15 LR8 ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_and_tile }}.L batch ;;
    HALT ;;
