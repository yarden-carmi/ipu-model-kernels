{% if out0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; DEC LR1 1 ; SET LR3 CR0 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR0 1 ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
stream:
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; INC LR0 1 ; BLT.S LR3 {{ cr.penultimate }} stream ;;
{% endif %}
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ;;
row:
    SET LR3 CR0 ;;
chunk:
    INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
    MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; B chunk ;;
last:
    MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR2 1 ; BLT.S LR2 {{ cr.lastrow }} row ;;
    HALT ;;
{% endif %}
