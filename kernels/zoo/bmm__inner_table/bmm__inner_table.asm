    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 {% if i %}; INC LR0 1{% endif %} ;;
    {% endfor %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
column:
    SET LR6 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
row:
    SET LR5 CR0 ; SET LR4 CR0 ;;
batch:
    SET LR9 LR0 ; SET LR11 LR7 ; SET LR8 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if in0_d3 <= 128 else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.width }}.{{ 'H' if in0_d3 <= 128 else 'L' }} ; INC LR9 1 ; INC LR11 1 {% if in0_d3 > 128 %}; LD.MULT R0 LR9 {{ cr.in0 }}{% endif %} ;;
    {% for i in range(1, (in0_d3 + 127) // 128) %}
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} ; INC LR9 1 ; INC LR11 1 {% if not loop.last %}; LD.MULT R0 LR9 {{ cr.in0 }}{% endif %} ;;
    {% endfor %}
    ADD LR0 LR0 {{ cr.groups }}.H ; INC LR4 1 ; INC LR5 1 ; BLT.S LR4 {{ cr.groups }}.L batch ;;
    {% if out0_d1 == 1 %}
    INC LR6 1 ; BLT.S LR6 {{ cr.rows }}.L next_row ;;
    {% endif %}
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
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% if out0_d1 == 1 %}
    B row_end ;;
next_row:
    SET LR5 CR1 ; SET LR4 CR0 ; SET LR0 LR9 ; B batch ;;
row_end:
    {% else %}
    ADD LR2 LR2 {{ cr.rows }}.H ;;
    SET LR0 LR2 ; INC LR6 1 {% if out0_d2 > 1 %}; BLT.S LR6 {{ cr.rows }}.L row {% endif %} ;;
    {% endif %}
    {% if out0_d2 > 1 and out0_d1 == 1 %}
    BLT.S LR6 {{ cr.rows }}.L row ;;
    {% endif %}
    ADD LR7 LR7 {{ cr.rows }}.H ; INC LR3 1 ; BLT.S LR3 {{ cr.cols }} column ;;
    HALT ;;
