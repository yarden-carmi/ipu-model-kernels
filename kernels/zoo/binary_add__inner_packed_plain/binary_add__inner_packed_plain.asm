    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR2 {{ in0_d3 }} ;;
channel:
    SET LR6 CR0 ; SET LR7 LR3 ;;
batch:
    SET LR8 CR0 ; SET LR9 LR7 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
row:
    MULT.RC.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ; SET LR5 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR8 1 ;;
{% if in0_d2 > 1 %}
{% if in0_d2 % 2 %}
    BEQ LR8 {{ cr.hfull }} next_batch ;;
{% endif %}
    MULT.RC.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ; SET LR5 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR8 1 ; INC LR9 1 ; BLT.S LR8 {{ cr.h }} row ;;
{% endif %}
next_batch:
    ADD LR7 LR7 {{ cr.nstep }} ; INC LR6 1 ; BLT.S LR6 {{ cr.n }} batch ;;
    ADD LR3 LR3 {{ cr.plane }} ; INC LR4 1 ; BLT.S LR4 {{ cr.c }} channel ;;
    HALT ;;
