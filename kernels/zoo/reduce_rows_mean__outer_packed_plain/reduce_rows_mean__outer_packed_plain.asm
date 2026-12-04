{% set scale = cr.inv %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
channel:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
    BEQ LR3 {{ cr.columns }} last ;;
spatial:
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ cr.packed }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.packed }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.column_limit }} spatial ;;
last:
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.active }}.L ; INC LR1 1 ;;
    BEQ {{ cr.qf_in0 }} {{ cr.qf_out0 }} store ;;
    MULT.VE LR0 {{ cr.bias }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BLT.S LR1 {{ cr.input_rows }} channel ;;
    HALT ;;
