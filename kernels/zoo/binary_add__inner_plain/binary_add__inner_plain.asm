    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
plane:
    SET LR3 CR0 ;;
pair:
    SET LR4 LR1 ; SET LR5 CR0 ; ADD LR8 LR3 CR1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% if out0_d2 > 1 %}
gather:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; ADD LR7 LR5 {{ cr.height_offset }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR5 1 ; ADD LR4 LR4 {{ cr.in_stride }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR5 {{ cr.height }} gather ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; ADD LR7 LR5 {{ cr.height_offset }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; ADD LR4 LR4 {{ cr.in_stride }} ; LD.MULT R0 LR2 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; SET LR9 LR2 ; INC LR2 1 ; INC LR3 2 ; BLT.S LR3 {{ cr.width }} pair ;;
    SET LR1 LR4 ; INC LR6 1 ; BLT.S LR6 {{ cr.planes }} plane ;;
    HALT ;;
