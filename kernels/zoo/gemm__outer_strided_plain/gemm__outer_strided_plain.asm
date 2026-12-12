{# The view transposes the two inner dimensions of each batch. #}
{% set ratio = in0_d1 // in0_d2 %}
{% set perrow = 128 // ratio %}
{% macro mac(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; DEC LR5 1 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.wlo }} LR1 ;;
    {{ mac('LR0', 'CR1', true) }} ; INC LR4 1 ;;
    {{ mac('LR1', 'CR1') }} ; SET LR2 LR8 ; SET LR3 LR11 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR9 1 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR7 {{ cr.inner }} ;;
    INC LR2 1 ; DEC LR7 1 ; DEC LR3 {{ ratio }} ;;
lane:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 {{ ratio }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.wlo }} LR1 ;;
    {{ mac('LR0', 'LR3') }} ; INC LR4 1 ;;
    {{ mac('LR1', 'LR3') }} ; DEC LR7 1 ; BNE LR7 CR0 lane ;;
    SET LR3 LR11 ; DEC LR9 1 ; BNE LR9 CR0 chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR0 tile ;;
    ADD LR8 LR8 {{ cr.inputstep }} ; INC LR10 1 ; BLT.S LR10 {{ cr.poslast }} row ;;
    SET LR10 CR0 ; INC LR11 1 ; SET LR8 LR12 ; BLT.S LR11 {{ cr.ratiolast }} row ;;
    SET LR11 CR0 ; SET LR8 LR12 ;;
    INC LR12 {{ (in0_d1 + 127) // 128 }} ;;
    SET LR8 LR12 ; BLT.S LR12 LR15 row ;;
    HALT ;;
