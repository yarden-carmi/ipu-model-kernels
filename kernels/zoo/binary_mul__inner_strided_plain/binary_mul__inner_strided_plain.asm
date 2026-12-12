    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    DEC LR1 1 ; INC LR4 64 ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
{% if out0_d3 == 64 %}
{% if (out0_d0 * out0_d1 * out0_d2) % 2 %}
    BEQ LR3 {{ cr.rows }} end ;;
{% endif %}
    MULT.RC.VV LR4 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
{% endif %}
    BLT.S LR3 {{ cr.rows }} loop ;;
end:
    HALT ;;
