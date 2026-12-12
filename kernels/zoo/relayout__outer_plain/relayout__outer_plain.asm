    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
group:
    SET LR4 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
{% if in0_d1 > 128 %}
full_row:
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; INC LR4 1 ; BLT.S LR4 {{ cr.full_limit }} full_row ;;
{% endif %}
    MULT.RC.VE LR2 CR1 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
