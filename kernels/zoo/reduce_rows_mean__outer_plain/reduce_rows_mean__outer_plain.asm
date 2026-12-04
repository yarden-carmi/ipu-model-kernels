{% set scale = cr.inv %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
channel:
    SET LR1 LR2 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
    BEQ LR3 {{ cr.columns }} last ;;
spatial:
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ cr.packed }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.packed }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.channels }} ; INC LR3 1 ; BLT.S LR3 {{ cr.column_limit }} spatial ;;
last:
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.active }}.L ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
