    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 128 ; SET LR6 CR0 ;;
group:
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR3 CR0 ;;
{% if in0_d3 == 14 and in0_d2 == 14 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
{% else %}
row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.rowsm1 }} row ;;
{% endif %}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.groupsm1 }} group ;;
    HALT ;;
