{% if in0_d1 <= 128 and in0_d0 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;; DEC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
loop_single:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR0 1 ; INC LR3 1 ;;
    BLT.S LR0 {{ cr.rows }} loop_single ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;; DEC LR3 1 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    INC LR1 1 ;;
    BEQ LR1 {{ cr.blocks }} last ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR0 1 ; INC LR3 1 ; B next ;;
last:
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR0 1 ; INC LR3 1 ;;
    SET LR1 CR0 ;;
next:
    BLT.S LR0 {{ cr.rows }} loop ;;
    HALT ;;
{% endif %}
