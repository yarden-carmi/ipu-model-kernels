    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
row:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR4 CR0 ; SET LR5 LR2 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
reduce:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; BLT.S LR4 LR10 reduce ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR6 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR0 {{ cr.ds }}.L ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR6 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    LD.MULT.CYCLIC LR12 CR0 LR7 ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VE LR7 LR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    SET LR7 LR14 ;;
    DEC LR7 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR7 ; INC LR7 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    SET LR7 LR15 ;;
    DEC LR7 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR7 ; INC LR7 1 ;;
{% endfor %}
    MULT.RC.VS LR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.ds }}.L ; ACTIVATE.QUANTIZE reciprocal {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; ADD LR8 LR8 LR11 ;;
    BLT.S LR3 {{ cr.s0_m }} next ;;
    SET LR3 CR0 ; ADD LR2 LR2 {{ cr.s0_k }} ; INC LR9 1 ;;
    SET LR8 LR9 ;;
next:
    BLT.S LR1 {{ cr.total }} row ;;
    HALT ;;
