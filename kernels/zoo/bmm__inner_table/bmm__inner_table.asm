    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 {% if i %}; INC LR0 1{% endif %} ;;
    {% endfor %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR0 1 ;;
group:
    SET LR5 CR0 ; SET LR6 CR0 ;;
row:
    SET LR7 CR0 ; SET LR8 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.width }}.L ; INC LR7 1 ;;
    {% if (in0_d3 + 127) // 128 <= 32 %}
    {% for i in range(1, (in0_d3 + 127) // 128) %}
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.L ; INC LR7 1 ;;
    {% endfor %}
    {% else %}
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ; INC LR7 1 ;;
chunk:
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.L ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ; INC LR7 1 ; BLT.S LR7 {{ cr.chunks }} chunk ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.L ;;
    {% endif %}
    INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.rows }} row ;;
store:
    LD.MULT R0 LR8 {{ cr.guard }} ;;
    MULT.VE LR8 CR1 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR8 ; SET LR9 CR1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.RC.VE LR8 LR8 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR8 {{ cr.guard }} ;;
    MULT.VE LR8 CR1 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.RC.VE LR8 LR8 0 LR8 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
