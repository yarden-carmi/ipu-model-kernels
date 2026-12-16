    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR8 CR0 ; SET LR9 LR1 ;;
row:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR10 LR2 ; SET LR11 CR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; SET LR12 {{ cr.s0_n }} ; DEC LR11 1 ;;
{% if s0_n > 1 %}
    DEC LR12 3 ;;
column:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.dotds }}.L ; LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR10 1 ; INC LR11 1 ; BLT.S LR11 LR12 column ;;
{% endif %}
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.dotds }}.L ; INC LR11 1 ;;
    LD.MULT R0 LR4 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR9 LR9 {{ cr.arows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.s0_m }} row ;;
    ADD LR2 LR2 {{ cr.s0_n }} ; ADD LR3 LR3 {{ cr.s0_k }} ; INC LR6 1 ;;
    BEQ LR6 {{ cr.s0_b }} done ;;
    SET LR5 CR0 ;;
    INC LR5 128 ;;
    BLT.S LR3 LR5 head ;;
    SUB LR3 LR3 LR5 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
