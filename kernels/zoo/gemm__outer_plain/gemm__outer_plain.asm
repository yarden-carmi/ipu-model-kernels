{# Output rows traverse x then y, while input rows traverse y then x. #}
{% macro mac(slot, scalar, first=false) %}MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 127 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR0', 'CR1', true) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR0', 'CR1') }} ; SET LR2 LR8 ; SET LR9 {{ cr.k }} ; SET LR3 CR0 ;;
    DEC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
fast_scalar:
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR9 1 ; BNE LR9 CR1 fast_scalar ;;
    DEC LR4 1 ; B scalar_done ;;
{% else %}
scalar:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
    {{ mac('LR0', 'LR3') }} ; DEC LR9 1 ; BEQ LR9 CR1 scalar_done ;;
    BLT.S LR3 LR15 scalar ;;
    SET LR3 CR0 ; INC LR2 1 ;;
    DEC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; B scalar ;;
{% endif %}
scalar_done:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR10 1 ; BEQ LR10 CR1 done ;;
    INC LR11 1 ; ADD LR8 LR8 {{ cr.in_step }} ; BLT.S LR11 {{ cr.height }} row ;;
    SET LR11 CR0 ; INC LR12 1 ; ADD LR13 LR13 {{ cr.chunks }} ;;
    SET LR8 LR13 ; BLT.S LR12 {{ cr.width }} row ;;
    SET LR12 CR0 ; SUB LR13 LR13 {{ cr.in_step }} ; ADD LR13 LR13 {{ cr.chunks }} ;;
    ADD LR13 LR13 LR14 ; SET LR8 LR13 ; B row ;;
done:
    HALT ;;
