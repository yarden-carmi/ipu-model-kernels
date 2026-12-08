{% macro compute() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{% endmacro %}
{% macro compute_single() %}
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.pair }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR0 {{ cr.pair }}.L ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    SET LR5 {{ cr.slot }} ; SET LR8 {{ cr.in0_d1 }} ;;
    BEQ LR8 CR1 single ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 {{ cr.last_row }} row ;;
    BEQ LR2 CR0 tail ;;
row:
    {{ compute() }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 {{ cr.penultimate }} row ;;
tail:
    {{ compute() }} ; INC LR3 1 ; HALT ;;
single:
    # The two-lane window straddles the floor row and the current input row.
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 {{ cr.last_row }} single_row ;;
    BEQ LR0 CR0 single_tail ;;
single_row:
    {{ compute_single() }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 {{ cr.penultimate }} single_row ;;
single_tail:
    {{ compute_single() }} ; INC LR3 1 ; HALT ;;
