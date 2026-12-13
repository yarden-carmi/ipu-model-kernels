    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 LR3 ;;
column:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR8 LR2 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; DEC LR9 1 ;;
{% if s0_m > 1 %}
row:
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.arows }} ; INC LR9 1{% if s0_m > 2 %} ; BLT.S LR9 {{ lr.looplast }} row{% endif %} ;;
{% endif %}
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.L ; INC LR9 1 ;;
    LD.MULT R1 LR7 {{ cr.bias }} ; SET LR10 {{ lr.limit }} ;;
    MULT.VE LR10 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;
    INC LR1 1 ; INC LR6 1 ;;
    ADD LR7 LR7 {{ lr.groups }} ; BLT.S LR6 {{ cr.s0_n }} column ;;
    INC LR3 1 ; ADD LR5 LR5 {{ cr.s0_k }} ;;
    BLT.S LR5 {{ lr.limit }} next_head ;;
    DEC LR5 128 ; INC LR2 1 ;;
next_head:
    BLT.S LR3 {{ lr.groups }} head ;;
    HALT ;;
