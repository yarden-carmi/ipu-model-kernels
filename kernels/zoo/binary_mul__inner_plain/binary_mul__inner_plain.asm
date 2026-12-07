    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SUB LR7 LR0 CR1 ;;
channel:
    LD.MULT R0 LR4 {{ cr.in1 }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d2 > 1 %}
row:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR7 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.penultimate }} row ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR1 1 ;;
    INC LR5 1 ; INC.MODP2 LR3 CR1 7 ; BGE.S LR5 {{ cr.channels }} finish ;;
    BNE LR3 CR0 channel ;;
    INC LR4 1 ; B channel ;;
finish:
    HALT ;;
