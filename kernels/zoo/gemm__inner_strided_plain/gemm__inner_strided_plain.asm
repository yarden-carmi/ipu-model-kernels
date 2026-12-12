{# Tile N across the lanes and broadcast K directly from the merged input.
   Walk physical input rows without reading their padding as K values. #}
{% macro mac(prefetch) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR7 lane{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR10 {{ cr.s0_m }} ; SET LR12 {{ cr.input_width }} ;;
    DEC LR5 1 ; DEC LR12 1 ; DEC LR11 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR2 LR8 ; SET LR3 LR11 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR9 {{ cr.s0_k }} ;;
chunk:
    SUB LR13 LR12 LR3 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    BLT.S LR9 LR13 partial ;;
    SET LR7 LR12 ; B prepare ;;
partial:
    SET LR13 LR9 ; ADD LR7 LR3 LR9 ;;
prepare:
    SUB LR9 LR9 LR13 ; DEC LR7 2 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    BLT.S LR7 LR3 last_lane ;;
lane:
    {{ mac(true) }}
last_lane:
    {{ mac(false) }}
    BNE LR3 LR12 finish_k ;;
    INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; BNE LR9 CR0 chunk ;;
finish_k:
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR8 LR2 ; SET LR11 LR3 ;;
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
