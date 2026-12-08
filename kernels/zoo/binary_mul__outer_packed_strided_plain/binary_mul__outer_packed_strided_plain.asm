    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; DEC LR13 1 ;;
{% if out0_d2 <= 64 or out0_d2 % 64 == 0 %}
fast_loop:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR4 1 ; INC LR5 1 ;;
    BEQ LR4 LR15 fast_batch ;;
    INC LR1 1 ; BLT.S LR1 LR13 fast_loop ;;
    HALT ;;
fast_batch:
    SET LR4 CR0 ; ADD LR5 LR5 {{ cr.input_gap }} ;;
    INC LR1 1 ; BLT.S LR1 LR13 fast_loop ;;
    HALT ;;
{% else %}
loop:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR3 LR14 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BEQ CR0 CR0 advance ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR3 CR0 ;;
advance:
    INC LR4 1 ; INC LR5 1 ;;
    BEQ LR4 LR15 next_batch ;;
    INC LR1 1 ; BLT.S LR1 LR13 loop ;;
    HALT ;;
next_batch:
    SET LR4 CR0 ; ADD LR5 LR5 {{ cr.input_gap }} ;;
    INC LR1 1 ; BLT.S LR1 LR13 loop ;;
    HALT ;;
{% endif %}
