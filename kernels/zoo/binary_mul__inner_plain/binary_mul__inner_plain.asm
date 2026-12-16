{% macro act() %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR4 CR0 ;;
group:
    SET LR3 CR0 ;;
    BEQ LR3 {{ cr.nfull }} tail ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ act() }}{{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.nfull }} chunk ;;
tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ act() }}{{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR4 {{ cr.groupsm1 }} group ; INC LR4 1 ;;
    HALT ;;
