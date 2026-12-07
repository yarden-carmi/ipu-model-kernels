    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
group:
    {% if (out0_d1 * out0_d3 + 127) // 128 <= 32 %}
    {% for i in range((out0_d1 * out0_d3 + 127) // 128) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail if loop.last and (out0_d1 * out0_d3) % 128 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
    {% else %}
    SET LR3 CR0 ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.outrows }} full_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    B done_store ;;
full_store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
done_store:
    BLT.S LR3 {{ cr.outrows }} row ;;
    {% endif %}
    SUB LR1 LR1 {{ cr.outrows }} ; INC LR4 1 ;;
    ADD LR1 LR1 {{ cr.inrows }} ;;
    BLT.S LR4 {{ cr.groups }} group ;;
    HALT ;;
