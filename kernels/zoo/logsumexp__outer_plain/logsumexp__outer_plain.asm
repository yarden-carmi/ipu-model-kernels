    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_ones }}.L {{ cr.ones }} LR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
    INC LR5 128 ;;
column:
    SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR2 CR15.L ; INC LR1 1 ; INC LR4 1 ;;
    BEQ LR4 {{ cr.chunks }} last_chunk_done ;;
chunks:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR4 1 ;;
    BEQ LR4 {{ cr.chunks }} last_chunk ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.MAX LR2 CR15.L ; INC LR1 1 ; B chunks ;;
last_chunk:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.MAX LR2 {{ cr.red_tail }}.L ; INC LR1 1 ;;
last_chunk_done:
    INC LR2 1 ; INC LR3 1 ;;
    BEQ LR2 LR5 write_row ;;
    BLT.S LR3 {{ cr.columns }} column ;;
    B write_tail ;;
write_row:
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    {% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    {% for i in range(3) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR2 CR0 ;;
    INC LR6 1 ;;
    BLT.S LR3 {{ cr.columns }} column ;;
    HALT ;;
write_tail:
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    {% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    {% for i in range(3) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 CR15.L {{ cr.qf_ones }}.L ; ACC.ADD ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    HALT ;;
