    {% macro row(ds) %}
        LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
        LD.MULT R0 LR2 {{ cr.in1 }} ;;
        MULT.RC.VV LR3 R0 0 LR3 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
        ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
        INC LR1 1 ; INC LR2 1 ;;
    {% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
group:
    SET LR4 CR0 ;;
    BGE.S LR4 {{ cr.tail_rows }} tail ;;
full:
    {{ row(cr.ds80) }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tail_rows }} full ;;
tail:
    {{ row(cr.dstail) }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.groups }} group ;;
    HALT ;;
