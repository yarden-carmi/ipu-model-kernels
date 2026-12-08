    LD.MULT R0 LR0 {{ cr.in1 }} ;;
channel:
    SET LR3 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% if in0_d3 > 1 %}
pixel:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR14 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.width_end }} pixel ;;
{% endif %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ;;
    INC LR4 1 ; INC.MODP2 LR1 LR13 7 ; BGE.S LR4 {{ cr.channels_end }} finish ;;
    BNE LR1 CR0 channel ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; B channel ;;
finish:
    HALT ;;
