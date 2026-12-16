{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 {{ cr.slot }} ;;
    DEC LR3 1 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.scalar }} LR5 ;;
group:
    SET LR4 CR0 ;;
    BEQ LR4 {{ cr.chunks_m1 }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.chunks_m1 }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
