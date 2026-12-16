{% macro act() %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% endmacro %}
{% set coeff = 'CR1' if in0_d3 == 32 else cr.scale %}
{% if in0_d2 % (4 if in0_d2 >= 4 else in0_d2) == 0 and (in0_d3 * (4 if in0_d2 >= 4 else in0_d2)) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; DEC LR1 1 ;;
stream:
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.endrow }} stream ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR4 CR0 ;;
group:
    SET LR3 CR0 ;;
    BEQ LR3 {{ cr.nfull }} tail ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ act() }}{{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.nfull }} chunk ;;
tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ act() }}{{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR4 {{ cr.groupsm1 }} group ; INC LR4 1 ;;
    HALT ;;
{% endif %}
