{% macro scatter(advance=false, prefetch=false) %}
    MULT.VE LR14 CR1 0 LR14 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD12 7 {% if advance %}; ADDBI LRD12 1{% endif %} {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR10 CR0 ; SET LR5 CR0 ;;
plane:
    SET LR2 LR10 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
row:
    SET LR4 LR1 ; SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR11 CR0 ; INC LR7 1 ;;
    INC LR11 128 ;;
    BNE LR7 {{ cr.oc }} gather ;;
    SET LR11 CR0 ;;
    INC LR11 {{ (in0_d2 - 1) % 128 + 1 }} ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR11 CR1 singleton ;;
    {{ scatter(prefetch=true) }} ; INC LR6 2 ;;
    BLT.S LR11 LR6 finish_gather ;;
gather_next:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR11 gather_next ;;
finish_gather:
    {{ scatter(advance=true) }} ; B gathered ;;
singleton:
    {{ scatter() }} ;;
gathered:
    ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R1 LR2 {{ cr.operand }} ; SET LR6 CR0 ;;
    INC LR6 128 ; BEQ LR7 {{ cr.oc }} tail_add ;;
    MULT.VE LR6 CR1 0 LR14 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
tail_add:
    MULT.VE LR6 CR1 0 LR14 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.partial_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR7 {{ cr.oc }} tile ;;
    ADD LR2 LR2 {{ cr.row_step }} ; INC LR3 1 ; ADDBI LRD8 1 ;;
    SET LR11 LR3 ;;
    INC.MODP2 LR11 CR0 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR1 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
same_chunk:
    BLT.S LR3 {{ cr.width }} row ;;
    ADD LR1 LR1 {{ cr.plane_advance }} ; INC LR0 1 ; ADD LR10 LR10 {{ cr.oc }} ;;
    INC LR5 1 ;;
    SET LR6 CR0 ;;
    INC LR6 {{ in0_d1 }} ;;
    BLT.S LR5 LR6 next_plane ;;
    SET LR5 CR0 ;;
    ADD LR10 LR10 LR15 ;;
next_plane:
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
