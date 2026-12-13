{# Input K lanes are broadcast against a row of output-channel weights. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false, more=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR3 1{% if more %} ; {{ load('LR0') }} ; BLT.S LR3 LR7 lane{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ; SET LR12 {{ cr.width }} ;;
    DEC LR12 1 ; DEC LR5 1 ; SET LR11 CR0 ; BNE {{ cr.qf_in0 }} {{ cr.e3_qf }} row ;;
    SET LR11 {{ cr.panel_rows }} ;;
row:
    SET LR4 LR11 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ; {{ load('LR0') }} ;;
    {{ mac('CR1', first=true) }}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 LR12 ; BNE LR9 CR0 prepare ;;
    SET LR7 {{ cr.last }} ;;
prepare:
    {{ load('LR0') }} ; DEC LR3 1 ; BEQ LR7 CR0 last_lane ;;
    DEC LR7 2 ;;
lane:
    {{ mac('LR3', more=true) }}
last_lane:
    {{ mac('LR3') }}
    BNE LR9 CR0 chunk ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
