    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 {% if i %}; INC LR0 1{% endif %} ;;
    {% endfor %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
batch:
    SET LR9 LR2 ; SET LR11 CR0 ; SET LR8 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR4 CR0 ; ADD LR10 LR11 {{ cr.groups }}.H ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.w }} LR8 ; INC LR11 1 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; INC LR4 1 ;;
dot:
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR11 {{ cr.groups }}.H ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.w }} LR8 ; INC LR11 1 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.cols }} dot ;;
    LD.MULT R0 LR8 {{ cr.guard }} ;;
    MULT.VE LR8 CR1 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_guard }}.L {{ cr.tmp }} LR8 ; SET LR9 CR1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.RC.VE LR8 LR8 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR8 {{ cr.guard }} ;;
    MULT.VE LR8 CR1 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_guard }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.RC.VE LR8 LR8 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR2 LR2 {{ cr.rows }}.H ; INC LR3 1 ;;
    INC LR1 1 ; BLT.S LR3 {{ cr.groups }}.L batch ;;
    HALT ;;
