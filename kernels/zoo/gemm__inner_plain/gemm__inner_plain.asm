{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    SET LR14 {{ cr.batches }} ; DEC LR15 1 ;;
batch:
    SET LR12 {{ cr.n }} ; SET LR11 CR0 ;;
channel:
    SET LR9 {{ cr.groups }} ; SET LR8 LR13 ;;
group:
    SET LR7 CR0 ; SET LR6 {{ cr.lanes }} ; INC LR15 1 ;;
    BNE LR9 CR1 row ;;
    SET LR6 {{ cr.lastrows }} ;;
row:
    SET LR4 LR11 ;;
    LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; SET LR2 LR8 ; SET LR3 {{ cr.chunks }} ; INC LR4 1 ;;
{% for i in range(2) %}
    LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR4 1 ;;
{% endfor %}
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for i in range(2) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR4 1 ;;
{% endfor %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR2 1 ; INC LR4 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 dot ;;
    SET LR8 LR2 ; INC LR7 1 ;;
    BLT.S LR7 LR6 row ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 last_group ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    B group ;;
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;
    ADD LR11 LR11 {{ cr.wstep }} ; DEC LR12 1 ;;
    BNE LR12 CR0 channel ;;
    SET LR13 LR8 ; DEC LR14 1 ;;
    BNE LR14 CR0 batch ;;
    HALT ;;
