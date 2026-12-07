    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if in0_d1 % 128 != 0 %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.row_width }} full_row ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    SET LR2 CR0 ;;
    BEQ CR0 CR0 next_row ;;
full_row:
{% endif %}
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% if in0_d1 % 128 != 0 %}
next_row:
{% endif %}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} row_loop ;;
    HALT ;;
