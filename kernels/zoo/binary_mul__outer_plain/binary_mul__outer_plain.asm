    SET LR0 CR0 ; SET LR4 CR0 ; SET LR3 CR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SUB LR5 LR0 CR1 ;;
block:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
channel:
    {% if in0_d3 <= 32 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {% for i in range(in0_d3) %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR4 1 {% if not loop.last %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %} ;;
    {% endfor %}
    {% else %}
    SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
width_loop:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.width }} width_loop ;;
    {% endif %}
    INC LR2 1 ; INC LR3 1 ; BEQ LR3 {{ cr.last_inner }} finish ;;
    BLT.S LR2 {{ cr.lanes }} channel ;;
    SET LR2 CR0 ; INC LR1 1 ; B block ;;
finish:
    HALT ;;
