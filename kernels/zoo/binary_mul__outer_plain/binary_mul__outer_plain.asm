    {% if in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; DEC LR1 1 ; SET LR3 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
pixel_fast:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0
    ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.before_last_pixel }} pixel_fast ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
    {% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR2 CR0 ; DEC LR4 1 ;;
pixel:
    SET LR3 CR0 ; BEQ {{ cr.last_block }} CR0 last ;;
block:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
    ; INC LR1 1 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.before_last_block }} block ;;
last:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
    ; INC LR1 1 ; INC LR4 1 ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.last_pixel }} pixel ;;
    HALT ;;
    {% endif %}
