{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro step(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load() }} ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    {{ step('CR1', true) }} ; {{ load() }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR2 1 ; DEC LR11 1 ; INC LR12 125 ;;
    DEC LR9 1 ;;
    BNE LR9 CR0 lane ;;
    SET LR12 CR0 ;;
{% if k % 128 == 1 %}
    B last_lane ;;
{% elif k % 128 == 2 %}
    DEC LR12 1 ;;
{% elif k % 128 %}
    INC LR12 {{ (k % 128) - 3 }} ;;
{% else %}
    INC LR12 125 ;;
{% endif %}
lane:
    {{ step('LR11') }} ; {{ load() }} ; INC LR11 1 ; BLT.S LR11 LR12 lane ;;
last_lane:
    {{ step('LR11') }} ; {{ load() }} ; INC LR11 1 ;;
    BNE LR9 CR0 chunk ;;
end_k:
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
