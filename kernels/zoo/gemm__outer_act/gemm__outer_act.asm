    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    INC LR10 64 ;;
group:
    SET LR5 CR0 ; SET LR6 LR1 ; SET LR7 CR0 ;;
    DEC LR5 1 ;;
channel:
    SET LR8 LR2 ; SET LR9 CR0 ;;
    SUB LR8 LR8 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
chunk:
    LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
    LD.MULT R1 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
    SET LR11 CR0 ;;
reduction:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.pitch }} ; ADD LR13 LR11 LR12 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; INC LR11 1 ; BEQ LR9 {{ cr.kminus }} finish ;;
    BLT.S LR11 LR12 reduction ;;
    B chunk ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.half if m >= 64 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% if m > 64 %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stage }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.stage }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    SET LR14 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.stage }} LR14 ;;
    LD.MULT.CYCLIC LR0 {{ cr.stage }} LR0 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR14 {{ cr.stage }} LR0 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if m <= 128 else cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    DEC LR6 1 ;;
{% endif %}
    ADD LR6 LR6 {{ cr.outpitch }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.n }} channel ;;
    INC LR1 2 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
