    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
row:
    SET LR3 CR0 ; SET LR4 LR11 ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
tile:
    SET LR5 CR0 ;;
column:
    SET LR6 LR1 ; SET LR7 LR4 ; SET LR8 CR0 ;;
{% if k > 128 %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endif %}
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.arows }} last_first ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.L ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.arows }} last_more ;;
inner:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dsfull }}.L ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.arows }} inner ;;
last_more:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dsfull }}.H ; B dot_done ;;
last_first:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.H ;;
dot_done:
    ADD LR4 LR4 {{ cr.arows }} ; INC LR3 1 ; INC LR5 1 ;;
    BEQ LR3 LR9 last_tile ;;
    BLT.S LR5 LR13 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR10 1 ;;
    INC LR12 1 ;;
    BEQ LR12 LR15 done ;;
    BLT.S LR10 {{ cr.m }} row ;;
    SET LR10 CR0 ; ADD LR11 LR11 {{ cr.rhs_batch }} ; B row ;;
done:
    HALT ;;
