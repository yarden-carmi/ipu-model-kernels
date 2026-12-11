    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR13 CR0 ;;
    INC LR13 62 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR12 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
reduce:
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR12 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; BLT.S LR12 LR13 reduce ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR15 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    MULT.RC.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.s0_m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    INC LR2 64 ; INC LR6 1 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
    SET LR9 {{ cr.tiles }} ;;
    {% for i in range(6) %} ADD LR9 LR9 LR9 ;; {% endfor %}
    ADD LR3 LR3 LR9 ;;
    BLT.S LR2 LR11 head ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B head ;;
full:
    MULT.RC.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
