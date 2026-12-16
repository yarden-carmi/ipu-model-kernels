    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ;;
{% if broadcast == 'col' %}
loop_col:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} col_full ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    SET LR3 CR0 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} loop_col ;;
    HALT ;;
col_full:
    DEC LR3 1 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} col_next ;;
    SET LR3 CR0 ;;
col_next:
    BLT.S LR1 {{ cr.rows }} loop_col ;;
{% else %}
loop_row:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 LR15 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} row_next ;;
    SET LR3 CR0 ; INC LR2 1 ;;
row_next:
    BLT.S LR1 {{ cr.rows }} loop_row ;;
{% endif %}
    HALT ;;
