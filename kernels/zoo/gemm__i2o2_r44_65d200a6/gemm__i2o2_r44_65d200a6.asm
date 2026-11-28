    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR5 1 ;;
channel:
    LD.MULT R0 LR4 {{ cr.w }} ;;
    SET LR7 CR0 ; INC LR4 1 ;;
pixel:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR7 ; SET LR3 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR3 1 ;;
    {% if k > 1 %}
mac:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.spatial }} ; INC LR3 1 ; BLT.S LR3 {{ cr.last }} mac ;;
    {% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.spatial_last }} pixel ;;
    INC LR4 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.n_last }} channel ;;
    HALT ;;
