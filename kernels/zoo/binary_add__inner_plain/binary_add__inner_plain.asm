    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
plane:
    SET LR3 CR0 ; SET LR4 CR0 ;;
group:
    SET LR5 LR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR9 LR4 ; DEC LR7 1 ; SET LR8 {{ cr.height }} ;;
    INC LR9 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d2 > 1 %}
gather:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR7 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR8 1 ; ADD LR5 LR5 {{ cr.chunks }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR6 1 ; BLT.S LR6 {{ cr.penultimate }} gather ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR7 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR8 1 ; ADD LR5 LR5 {{ cr.chunks }} ;;
    LD.MULT R0 LR2 {{ cr.bias }} ; SET LR8 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_bias }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR2 1 ; INC LR3 1 ; INC LR4 2 ; BLT.S LR3 {{ cr.groups }} group ;;
    SET LR1 LR5 ; INC LR15 1 ; BLT.S LR15 {{ cr.planes }} plane ;;
    HALT ;;
