    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d1 <= 128 %}
row:
    SET LR2 LR4 ; SET LR6 CR0 ;;
    SUB LR2 LR2 {{ cr.pixelstep }} ;;
pixel:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; ADD LR2 LR2 {{ cr.outstep }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR6 1 ; BLT.S LR6 {{ cr.xlast }} pixel ;;
    ADD LR4 LR4 {{ cr.chunks }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.in0_d2 }} row ;;
    ADD LR4 LR4 {{ cr.batchstep }} ; SET LR5 CR0 ;;
    BLT.S LR1 {{ cr.last }} row ;;
    HALT ;;
{% else %}
row:
    SET LR2 LR4 ; SET LR3 CR1 ; SET LR6 CR0 ;;
pixel:
    BLT.S LR3 {{ cr.chunks }} full ;;
    BEQ CR0 CR0 tail ;;
full:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.chunklast }} full ;;
tail:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    ADD LR2 LR2 {{ cr.pixelstep }} ; INC LR6 1 ; SET LR3 CR1 ; BLT.S LR6 {{ cr.xlast }} pixel ;;
    ADD LR4 LR4 {{ cr.chunks }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.in0_d2 }} row ;;
    ADD LR4 LR4 {{ cr.batchstep }} ; SET LR5 CR0 ;;
    BLT.S LR1 {{ cr.last }} row ;;
    HALT ;;
{% endif %}
