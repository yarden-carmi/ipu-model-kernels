{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.RC.VV LR6 R0 0 LR15 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR7 CR0 ; SET LR6 CR0 ;;
    SET LR15 CR0 ;;
group:
    SET LR3 CR0 ;;
    BLT.S LR3 {{ cr.full }} fullrow ;;
    BLT.S LR3 {{ cr.rows }} tailrow ;;
fullrow:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.RC.VV LR6 R0 0 LR15 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.fullm1 }} fullrow ;;
tailrow:
    {{ row(cr.tail) }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.groups }} group ;;
    HALT ;;
