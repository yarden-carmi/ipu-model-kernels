{# Broadcast each input lane into one output vector. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{# Ping-pong the high and residual weight rows. Drain at each chunk boundary. #}
{% macro dot(scalar, first=false, repeat=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load('LR1') }}{% if not first %} ; INC LR3 1{% endif %} ;;
    MULT.RC.VE LR1 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if repeat %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 loop_lane{% endif %} ;;
{% endmacro %}
{% macro dot_single(scalar, repeat=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if repeat %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 loop_single{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
{% if k == 1536 %}
{# Full input chunks: stream one weight plane first, then two for the remaining chunks. #}
{% macro segment(j, paired) %}
    SET LR3 CR0 ; SET LR7 CR0 ;;
    {{ load('LR0') }} ; DEC LR3 1 ; INC LR7 {{ 126 if paired else 125 }} ;;
part_{{ j }}:
{% if paired %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load('LR1') }} ; INC LR3 1 ;;
    MULT.RC.VE LR1 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load('LR0') }} ; BLT.S LR3 LR7 part_{{ j }} ;;
    {{ dot('LR3') }}
{% else %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; {{ load('LR0') }} ; BLT.S LR3 LR7 part_{{ j }} ;;
    {{ dot_single('LR3') }}
{% endif %}
{% endmacro %}
{% endif %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ;;
    {{ load('LR0') }} ;;
    {{ dot('CR1', true) }}
{% if k == 1536 %}
{% for j in range(k // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    {{ segment(j, j >= 5) }}
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 {{ cr.full_end }} ; BNE LR9 CR0 lane ;;
    SET LR7 {{ cr.end }} ;;
lane:
    DEC LR3 1 ;;
    {{ load('LR0') }} ; DEC LR7 1 ; BLT.S LR7 CR0 last_lane ;;
loop_lane:
    {{ dot('LR3', repeat=true) }}
last_lane:
    {{ dot('LR3') }}
    BNE LR9 CR0 chunk ;;
{% endif %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
