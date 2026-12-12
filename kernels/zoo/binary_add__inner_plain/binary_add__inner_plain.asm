{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 LR5 ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
    SET LR14 {{ cr.ones_row }} ; SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR14 {{ cr.operand }} LR0 ;;
    SET LR14 CR0 ;;
    SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
plane:
    SET LR15 CR0 ;;
    INC LR15 {{ in0_d0 // 2 }} ;;
    INC LR15 {{ in0_d0 - in0_d0 // 2 }} ;;
batch:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
row:
    SET LR4 LR10 ; SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR8 LR9 ; INC LR7 1 ;;
    BNE LR7 {{ cr.oc }} gather ;;
    SET LR8 CR0 ;;
    INC LR8 {{ (out0_d2 - 1) % 128 + 1 }} ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR8 CR1 singleton ;;
    {{ scatter(prefetch=true) }} ; INC LR6 2 ;;
    BLT.S LR8 LR6 finish_gather ;;
gather_next:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR8 gather_next ;;
finish_gather:
    {{ scatter(advance=true) }} ; B gathered ;;
singleton:
    {{ scatter() }} ;;
gathered:
    LD.MULT R0 LR3 {{ cr.operand }} ; ADD LR4 LR4 LR5 ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_operand }}.L ; ACC.ADD ;;
    BNE LR7 {{ cr.oc }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    B next_row ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    B tile ;;
next_row:
    ADD LR3 LR3 {{ cr.row_skip }} ; INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.out0_d3 }} row ;;
    ADD LR1 LR1 {{ cr.plane_rows }} ; DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    SUB LR3 LR3 {{ cr.plane_rewind }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d1 }} plane ;;
    HALT ;;
