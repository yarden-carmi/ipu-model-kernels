{% macro scatter(advance=false, prefetch=false) %}
    MULT.VE LR14 CR1 0 LR14 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD12 7 {% if advance %}; ADDBI LRD12 1{% endif %} {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR1 LR5 ; SET LR3 CR0 ;;
row:
    SET LR4 LR1 ; SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR11 CR0 ; INC LR7 1 ;;
    INC LR11 128 ;;
    BNE LR7 {{ cr.oc }} gather ;;
    SET LR11 LR15 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR11 CR1 singleton ;;
    {{ scatter(prefetch=true) }} ; INC LR6 2 ;;
    BLT.S LR11 LR6 finish ;;
next:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR6 1 ; BLT.S LR6 LR11 next ;;
finish:
    {{ scatter(advance=true) }} ; B gathered ;;
singleton:
    {{ scatter() }} ;;
gathered:
    BEQ LR7 {{ cr.oc }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR4 LR4 {{ cr.ic }} ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR1 LR4 {{ cr.ic }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.height }} row ;;
    INC LR0 1 ; ADDBI LRD8 1 ;;
    SET LR6 LR0 ;;
    INC.MODP2 LR6 CR0 7 ;;
    BNE LR6 CR0 same_chunk ;;
    INC LR5 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
same_chunk:
    BLT.S LR0 {{ cr.planes }} channel ;;
    HALT ;;
