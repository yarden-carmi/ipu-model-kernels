{% set h = in0_d2 %}
{% set qin = cr.qf_in0 ~ '.L' %}
{% set qmid = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set half = cr.half ~ '.L' %}
{# Interleave each input row with zero lanes and replicate edge guards. #}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    MULT.VE LR10 CR0 0 LR10 {{ full }} {{ qin }} ; ACC.ADD.FIRST ;;
gather:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ;;
    SET LR2 {{ cr.dst_lo }} ; SET LR3 {{ cr.dst_hi }} ;;
{% for i in range(4) %}
    MULT.VE LR10 CR1 0 LR10 {{ full }} {{ qin }} ; ACC.RESHAPE LRD0 LRD2 0 {% if i > 0 %}; ADDBI LRD0 8 ; ADDBI LRD2 16{% endif %} ;;
{% endfor %}
    SET LR0 LR8 ; SET LR1 LR8 ; SET LR2 LR9 ;;
    SET LR3 LR9 ;;
    MULT.VE LR10 CR1 0 LR10 {{ full }} {{ qin }} ; ACC.RESHAPE LRD0 LRD2 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qmid }} {{ cr.sparse }} LR12 ; BLT.S LR12 LR7 gather_next ;;
    B gather_end ;;
gather_next:
    INC LR12 1 ; B gather ;;
gather_end:
{% macro horizontal(prefetch) %}
    MULT.RC.VE LR2 {{ cr.w3 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR1 {{ cr.w3 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD ;;
    MULT.RC.VE LR0 {{ cr.w1 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD ;;
    MULT.RC.VE LR3 {{ cr.w1 }} 0 LR0 {{ full }} {{ qmid }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ half }} {{ qmid }} {{ cr.horizontal }} LR5 ; INC LR5 1 {% if prefetch %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.sparse }} LR0{% endif %} {% if prefetch == 'loop' %}; INC LR6 1 ; BLT.S LR6 LR7 horiz_y{% endif %} ;;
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
{% macro vertical(prefetch) %}
    MULT.RC.VE LR5 {{ cr.w1 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD.FIRST ; INC.MODP2 LR4 LR6 9 {% if prefetch %}; LD.MULT.CYCLIC LR7 {{ cr.horizontal }} LR3 ; INC LR7 1{% endif %} ;;
    MULT.RC.VE LR0 {{ cr.w1 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD ; INC.MODP2 LR3 LR6 9 ; INC.MODP2 LR5 LR6 9 ;;
    MULT.RC.VE LR1 {{ cr.w3 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD ; INC.MODP2 LR0 LR6 9 ;;
    MULT.RC.VE LR4 {{ cr.w3 }} 0 LR14 {{ full }} {{ qmid }} ; ACC.ADD ; INC LR8 1 ; INC.MODP2 LR1 LR6 9 ; INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 {% if prefetch %}; BLT.S LR10 LR11 vert_y{% endif %} ;;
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
    HALT ;;
