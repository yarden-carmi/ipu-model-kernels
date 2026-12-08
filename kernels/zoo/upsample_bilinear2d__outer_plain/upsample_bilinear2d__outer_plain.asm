{# 2x half-pixel interpolation. Transpose through 16-position x 8-channel
   tiles, then filter along each spatial axis on the lanes. #}
{% set h = in0_d2 %}
{% set w = in0_d3 %}
{% set qin = cr.qf_in0 ~ '.L' %}
{% set qmid = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set half = cr.half ~ '.L' %}

{# Tile transpose: one input position per word, eight channels routed. #}
    SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ; SET LR6 CR0 ;;
    SET LR5 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR5 1 ; SET LR15 CR0 ;;
{% for i in range((h * w - 1) // 255) %}    INC LR6 255 ;;{% endfor %}
    INC LR6 {{ (h * w - 1) % 255 }} ; INC LR15 {{ in0_d1 - 8 }} ;;
tile_channel:
    SET LR4 CR0 ;;
tile_x:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR2 {{ cr.src_lo }} ; SET LR3 {{ cr.src_hi }} ;;
{% for x in range(16) %}
    MULT.VE LR13 CR1 0 LR13 {{ full }} {{ qin }} ; ACC.RESHAPE LRD0 LRD2 0 ;
    {% if x < 15 %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }}{% if x %} ; ADDBI LRD2 8{% endif %} ;;
    {% else %}
    ADDBI LRD2 8 ; INC LR5 1 ; INC LR4 1 ;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qin }} {{ cr.tiles }} LR5 ;
    BLT.S LR4 LR6 tile_x ;;
    {% endif %}
{% endfor %}
    ADDBI LRD0 8 ; INC LR14 8 ; BLT.S LR14 LR15 tile_channel ;;

{# Gather a channel's 32 samples into the even lanes, starting at lane 2.
   The odd lanes stay zero across all gathers. The two guard values are
   read together through a window straddling the two tile slots. #}
{% macro gather(idx, step='', move='') %}
    MULT.RC.VE {{ idx }} CR1 0 LR10 {{ full }} {{ qin }} ; ACC.RESHAPE LRD0 LRD2 0 {{ (' ; ' ~ (step ~ ' ' ~ move).strip().rstrip(';')) if step or move else '' }} ;;
{% endmacro %}
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR6 CR0 ;;
    SET LR2 LR10 ; SET LR3 LR11 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR15 CR0 ; MULT.RC.VE LR10 CR0 0 LR10 {{ full }} {{ qmid }} ; ACC.ADD.FIRST ;;
    INC LR11 64 ; INC LR15 128 ; DEC LR14 1 ;;
gather_channel:
    INC LR6 {{ h }} ;;
gather_y:
    LD.MULT.CYCLIC LR13 {{ cr.tiles }} LR15 ; SET LR0 LR8 ; SET LR1 LR9 ; SET LR5 LR12 ;;
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.tiles }} LR10 ;;
{% for c in range(8) %}
    {{ gather('LR15', ('ADDBI LRD0 1 ; ADDBI LRD4 1 ;' if c else '')) }}
    {{ gather('LR15', 'ADDBI LRD2 16 ;', 'INC LR15 64 ;') }}
    {{ gather('LR10', 'ADDBI LRD2 16 ;', 'DEC LR15 64 ;') }}
    {{ gather('LR11', 'ADDBI LRD2 16 ;') }}
    MULT.RC.VE LR11 CR1 0 LR10 {{ full }} {{ qin }} ; ACC.RESHAPE LRD4 LRD6 6 ;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qmid }} {{ cr.sparse }} LR14 ;
    ADDBI LRD2 -48 ;
    {% if c == 0 %}INC LR14 1{% else %}INC LR14 {{ h }}{% endif %} ;;
{% endfor %}
    DEC LR14 {{ 7 * h }} ; INC LR13 1 ; DEC LR6 1 ; BNE LR6 CR1 gather_y ;;
    INC LR14 {{ 7 * h }} ; BLT.S LR13 {{ cr.tile_end }} gather_channel ;;

{# Apply [1/4,3/4] to each half-grid phase. Zero interleaving
   makes four shifted terms cover both phases with no weight table. #}
{% macro horizontal(prefetch) %}
    MULT.RC.VE LR2 {{ cr.w3 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR1 {{ cr.w3 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD ;;
    MULT.RC.VE LR0 {{ cr.w1 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD ;;
    MULT.RC.VE LR3 {{ cr.w1 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD ;
    ACTIVATE.QUANTIZE identity {{ half }} {{ qmid }} {{ cr.horizontal }} LR5 ; INC LR5 1
    {% if prefetch %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.sparse }} LR0{% endif %}
    {% if prefetch == 'loop' %}; INC LR6 1 ; BLT.S LR6 LR7 horiz_y{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR0 ;;
    INC LR2 2 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR3 3 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{ h - 3 }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ in0_d1 - 1 }} ; DEC LR5 1 ;;
horiz_channel:
    LD.MULT.CYCLIC LR4 {{ cr.sparse }} LR0 ; SET LR6 CR0 ;;
    {{ horizontal(true) }}
    ACTIVATE.QUANTIZE identity {{ half }} {{ qmid }} {{ cr.horizontal }} LR5 ; INC LR5 1 ;;
horiz_y:
    {{ horizontal('loop') }}
    {{ horizontal(false) }}
    ACTIVATE.QUANTIZE identity {{ half }} {{ qmid }} {{ cr.horizontal }} LR5 ; INC LR5 1 ; INC LR4 1 ; INC LR8 1 ; BLT.S LR8 LR9 horiz_channel ;;

{# Three consecutive horizontal rows in the ring. Each has a zero high
   half, so a window at slot+64 moves the following row to lanes 64..127. #}
{% macro vertical(prefetch) %}
    MULT.RC.VE LR5 {{ cr.w1 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD.FIRST ;
    INC.MODP2 LR4 LR6 9
    {% if prefetch %}; LD.MULT.CYCLIC LR7 {{ cr.horizontal }} LR3 ; INC LR7 1{% endif %} ;;
    MULT.RC.VE LR0 {{ cr.w1 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD ; INC.MODP2 LR3 LR6 9 ; INC.MODP2 LR5 LR6 9 ;;
    MULT.RC.VE LR1 {{ cr.w3 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD ; INC.MODP2 LR0 LR6 9 ;;
    MULT.RC.VE LR4 {{ cr.w3 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD ; INC LR8 1 ; INC.MODP2 LR1 LR6 9 ; INC LR10 1 ;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tiles }} LR8
    {% if prefetch %}; BLT.S LR10 LR11 vert_y{% endif %} ;;
{% endmacro %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR6 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR6 128 ; INC LR11 {{ h - 2 }} ; INC LR15 {{ in0_d1 - 1 }} ;;
    DEC LR7 1 ; DEC LR8 1 ; SET LR14 CR0 ;;
vert_channel:
    SET LR0 CR0 ; SET LR1 LR6 ; SET LR2 CR0 ;;
    ADD LR2 LR6 LR6 ; SET LR5 CR0 ; SET LR4 CR0 ;;
    ADD LR3 LR2 LR6 ; INC LR4 192 ; INC LR5 192 ;;
    ADD LR4 LR4 LR2 ; SET LR10 CR0 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.horizontal }} LR0 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.horizontal }} LR1 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.horizontal }} LR2 ;;
vert_y:
    {{ vertical(true) }}
    {{ vertical(false) }}
    INC LR13 1 ; BLT.S LR13 LR15 vert_channel ;;
    {# Repack pairs of 64-lane rows into groups of nine rows. #}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
    DEC LR8 1 ;;
repack_channel:
{% for group in range((oh + 8) // 9) %}
{% set count = [9, oh - group * 9] | min %}
{% for pair in range((count + 1) // 2) %}
    SET LR4 LR7 ; SET LR0 CR0 ;;
    INC LR4 {{ (group * 9 + pair * 2) // 2 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.tiles }} LR0 ; SET LR1 CR0 ;;
{% if group % 2 and pair * 2 + 1 < count %}
    INC LR4 1 ; INC LR1 128 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tiles }} LR1 ;;
{% endif %}
    SET LR2 CR0 ;;
    INC LR2 {{ ((group * 9) % 2) * 64 }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (half if pair * 2 + 1 >= count else full) }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% endfor %}
{% for pad in range(5 - (count + 1) // 2) %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% endfor %}
{% endfor %}
    INC LR7 {{ oh // 2 }} ; INC LR13 1 ; BLT.S LR13 LR15 repack_channel ;;
    HALT ;;
