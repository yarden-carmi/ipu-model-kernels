{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mac(slot, scalar, first=false) %}MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR10 {{ cr.s0_m }} ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR7 {{ cr.kblocks }} ;;
    {{ load('LR0') }} ;;
    {{ mac('LR0', 'CR1', true) }} ; {{ load('LR1') }} ;;
    {{ mac('LR1', 'CR1') }} ; {{ load('LR0') }} ;;
block:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
scalar:
    {{ mac('LR0', 'LR3') }} ; {{ load('LR1') }} ; INC LR3 1 ;;
    {{ mac('LR1', 'LR3') }} ; {{ load('LR0') }} ; BLT.S LR3 {{ cr.last_lane }} scalar ;;
    INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 block ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR4 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
