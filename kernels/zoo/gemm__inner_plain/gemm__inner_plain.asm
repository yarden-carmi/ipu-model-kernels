{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro dot(scalar, first=false, repeat=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% else %} ; INC LR3 1{% endif %}{% if repeat %} ; {{ load() }} ; BLT.S LR3 LR7 loop_lane{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
{% macro chunk_body(label, last) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;
    SET LR3 CR0 ; SET LR7 {{ cr.end if last else cr.full_end }} ;;
    DEC LR3 1 ;;
    {{ load() }} ; DEC LR7 1 ; BLT.S LR7 CR0 last_lane_{{ label }} ;;
    DEC LR7 1 ;;
loop_lane_{{ label }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; {{ load() }} ; BLT.S LR3 LR7 loop_lane_{{ label }} ;;
last_lane_{{ label }}:
    {{ dot('LR3') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ;;
    {{ load() }} ;;
    {{ dot('CR1', true) }}
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
    {{ chunk_body(i, loop.last) }}
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 {{ cr.full_end }} ; BNE LR9 CR0 lane ;;
    SET LR7 {{ cr.end }} ;;
lane:
    DEC LR3 1 ;;
    {{ load() }} ; DEC LR7 1 ; BLT.S LR7 CR0 last_lane ;;
    DEC LR7 1 ;;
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
