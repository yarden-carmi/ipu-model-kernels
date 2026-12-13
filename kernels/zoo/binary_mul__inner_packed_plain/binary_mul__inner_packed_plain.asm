    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR11 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    INC LR3 128 ;;
    INC LR3 128 ;;
    SET LR7 CR0 ;;
{% for i in range((in0_d0 * in0_d2 + 127) // 128) %}
    INC LR7 {{ [128, in0_d0 * in0_d2 - i * 128] | min }} ;;
{% endfor %}
row:
    SET LR5 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR5 {{ cr.c0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.c2 }} LR1 ;;
    MULT.RC.VV LR1 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.c4 }} LR1 ;;
    MULT.RC.VV LR1 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.c1 }} LR2 ;;
    MULT.RC.VE LR2 CR1 0 LR11 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.c5 }} LR2 ;;
    MULT.RC.VE LR2 CR1 0 LR11 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.c3 }} LR3 ;;
    MULT.RC.VE LR3 CR1 0 LR11 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.constrows }} chunk ;;
    INC LR6 1 ;;
    BLT.S LR6 LR7 row ;;
    HALT ;;
