{% macro mac(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; DEC LR5 1 ; SET LR12 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR8 CR0 ; SET LR11 LR12 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.wlo }} LR1 ;;
    {{ mac('LR0', 'CR1', true) }} ; INC LR4 1 ;;
    {{ mac('LR1', 'CR1') }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR9 1 ;;
reduction:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; ADD LR2 LR2 {{ cr.inputstep }} ;;
    {{ mac('LR0', 'LR11') }} ; LD.MULT.CYCLIC LR4 {{ cr.wlo }} LR1 ;;
    {{ mac('LR1', 'LR11') }} ; INC LR4 1 ; DEC LR9 1 ; BNE LR9 CR0 reduction ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR0 tile ;;
    INC LR10 1 ; INC LR11 {{ in0_d0 }} ; BLT.S LR11 {{ cr.inner }} next_row ;;
    SET LR11 LR12 ; INC LR8 1 ;;
next_row:
    BLT.S LR10 {{ cr.poslast }} row ;;
    INC LR12 1 ; BLT.S LR12 {{ cr.ratiolast }} batch ;;
    HALT ;;
