    # Identical padded layouts: stream physical rows without a lane permutation.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR1 ;;
    {% macro accumulate() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    {% endmacro %}
    {% macro store() %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    {% endmacro %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    DEC LR2 1 ; BLT.S LR1 {{ cr.last_row }} stream ;;
    B drain ;;
stream:
    {{ accumulate() }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ store() }} ; INC LR2 1 ; INC LR3 1 ; BLT.S LR1 {{ cr.last_row }} stream ;;
drain:
    {{ accumulate() }} ;;
    {{ store() }} ; INC LR2 1 ;;
    HALT ;;
