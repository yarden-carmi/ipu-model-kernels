    LD.MULT R0 LR0 {{ cr.lower }} ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
{% if in0_d1 > 128 %}
pixel:
    SET LR8 CR0 ;;
full:
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR8 LR7 full ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 LR6 pixel ;;
{% else %}
group:
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 LR6 group ;;
{% endif %}
    HALT ;;
