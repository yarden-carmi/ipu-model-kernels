{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.EE LR11 CR1 0 LR14 {{ full }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD12 7 {% if advance %}; ADDBI LRD12 1{% endif %}{% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
    SET LR14 CR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
batch:
    SET LR5 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
head:
    SET LR2 CR0 ;;
column:
    SET LR4 LR10 ; SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR1 ;;
    SET LR8 CR0 ; INC LR7 1 ;;
    INC LR8 128 ;;
    BNE LR7 {{ cr.oc }} gather ;;
    SET LR8 LR15 ;;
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
    ADD LR4 LR4 {{ cr.ic }} ; BEQ LR7 {{ cr.oc }} tail_store ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_in0 }}.L {{ cr.scaled }} LR3 ;;
    INC LR3 1 ; B tile ;;
tail_store:
    ACTIVATE.QUANTIZE identity {{ tail }} {{ cr.qf_in0 }}.L {{ cr.scaled }} LR3 ;;
    INC LR3 1 ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.out0_d3 }} column ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 {{ cr.batch_rows }} ; INC LR0 1 ;;
    BLT.S LR0 LR9 batch ;;
    SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
scale:
    LD.MULT R0 LR1 {{ cr.scaled }} ;;
    MULT.VE LR14 {{ cr.top }} 0 LR14 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.base }} 0 LR14 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR1 {{ cr.output_rows }} scale ;;
    HALT ;;
