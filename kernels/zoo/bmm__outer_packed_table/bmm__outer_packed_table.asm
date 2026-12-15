    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 {% if i %}; INC LR0 1{% endif %} ;;
    {% endfor %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
group:
    SET LR6 CR0 ; SET LR7 CR0 ;;
row:
    SET LR5 CR0 ; SET LR10 CR0 ;;
column:
    SET LR9 LR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.width }}.L ; INC LR7 1 ; INC LR11 1 {% if ((in0_d3 + 31) // 32) * ((in0_d2 * 32 + 127) // 128) > 1 %}; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }}{% endif %} ;;
    {% if ((in0_d3 + 31) // 32) * ((in0_d2 * 32 + 127) // 128) > 1 %}
    {% if ((in0_d3 + 31) // 32) * ((in0_d2 * 32 + 127) // 128) > 2 %}
    SET LR12 {{ cr.rows }}.H ;;
    DEC LR12 1 ;;
dot:
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.L ; INC LR7 1 ; INC LR9 1 ; INC LR11 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR11 LR12 dot ;;
    {% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.L ; INC LR7 1 ;;
    {% endif %}
    INC LR5 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.cols }} column ;;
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
    SET LR2 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR6 1 ; BLT.S LR6 {{ cr.rows }}.L row ;;
    ADD LR0 LR0 {{ cr.groups }}.H ; INC LR3 1 ; BLT.S LR3 {{ cr.groups }}.L group ;;
    HALT ;;
