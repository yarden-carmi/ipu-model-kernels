    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 {% if i %}; INC LR0 1{% endif %} ;;
    {% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR12 CR0 ; SET LR15 LR0 ;;
pass:
    SET LR6 CR0 ; SET LR5 CR0 ; SET LR2 LR14 ;;
row:
    SET LR7 LR15 ; SET LR4 CR0 ;;
column:
    SET LR9 LR2 ; SET LR11 LR7 ; SET LR8 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if in0_d3 <= 128 else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.width }}.{{ 'H' if in0_d3 <= 128 else 'L' }} ; ADD LR10 LR11 {{ cr.groups }}.H ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if in0_d3 <= 128 else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.{{ 'H' if in0_d3 <= 128 else 'L' }} ; INC LR9 1 {% if in0_d3 > 128 %}; LD.MULT R0 LR9 {{ cr.in0 }}{% endif %} ;;
    {% for i in range(1, (in0_d3 + 127) // 128) %}
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} ; ADD LR10 LR11 {{ cr.groups }}.H ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{ cr.in0 }}{% endif %} ;;
    {% endfor %}
    ADD LR7 LR7 {{ cr.rows }}.H ; INC LR4 1 ; INC LR5 1 ; BLT.S LR4 {{ cr.cols }}.L column ;;
    ADD LR2 LR2 {{ cr.rows }}.H ; INC LR6 1 ; BLT.S LR6 {{ cr.rows }}.L row ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.width }}.L {{ cr.qf_guard }}.L {{ cr.tmp }} LR12 ;;
    SET LR15 LR7 ; INC LR12 1 ; BLT.S LR12 CR1 pass ;;
    SET LR8 CR0 ; SET LR9 CR1 ; SET LR12 CR1 ;;
    INC LR12 1 ; SET LR13 CR1 ;;
    INC LR13 32 ;;
    {% for i in range(32) %}
    LD.MULT R0 LR8 {{ cr.tmp }} {% if i %}; INC LR12 1{% endif %} ;;
    LD.MULT.CYCLIC LR8 {{ cr.guard }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.guard }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.ADD ;;
    LD.MULT R0 LR12 {{ cr.guard }} ;;
    MULT.VE LR8 CR1 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE generic {{ cr.width }}.L {{ cr.qf_guard }}.L {{ cr.tmp }} LR12 ;;
    {% endfor %}
    SET LR12 CR1 ;;
    INC LR12 1 ; SET LR10 LR13 ;;
    INC LR10 1 ;;
    LD.MULT R0 LR10 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR8 ;;
sum_samples:
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.L {{ cr.qf_guard }}.L ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR8 ; BLT.S LR12 LR13 sum_samples ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; ADD LR0 LR0 {{ cr.groups }}.H ;;
    ADD LR0 LR0 {{ cr.groups }}.H ;;
    BLT.S LR0 {{ cr.tail }}.H batch ;;
    SET LR0 CR0 ; ADD LR14 LR14 {{ cr.cols }}.H ;;
    BLT.S LR3 {{ cr.groups }}.L batch ;;
    HALT ;;
