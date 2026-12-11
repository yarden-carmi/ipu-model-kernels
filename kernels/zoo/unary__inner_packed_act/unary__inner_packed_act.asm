    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
group:
{% if 4 * out0_d3 > 128 %}
    SET LR4 CR0 ;;
block:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.blocks_end }} block ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.all_groups_end }} group ;;
    HALT ;;
