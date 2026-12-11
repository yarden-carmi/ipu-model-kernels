    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% if out0_d1 <= 128 or out0_d1 % 128 == 0 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR2 CR0 ;;
{% if out0_d0 * out0_d2 * ((out0_d1 + 127) // 128) > 1 %}
loop:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.thirdlast }} loop ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% else %}
    SET LR4 CR0 ;;
loop_partial:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; BEQ LR4 {{ cr.chunk_last }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; B next_chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR4 CR0 ;;
next_chunk:
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate }} loop_partial ;;
{% endif %}
    HALT ;;
