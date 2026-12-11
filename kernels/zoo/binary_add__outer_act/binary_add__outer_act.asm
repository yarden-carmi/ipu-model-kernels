    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    INC LR15 128 ; DEC LR4 1 ;;
    SET LR5 LR15 ;;
channel:
    SET LR3 LR2 ; SET LR7 CR0 ;;
batch:
    SET LR8 CR0 ;;
width:
    SET LR12 LR3 ; SET LR6 CR0 ;;
height_chunk:
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
height:
    LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR14 1 ;;
{% if out0_d2 <= 128 %}
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; ADD LR12 LR12 {{ cr.row_step }} ; INC LR6 1 ; BLT.S LR6 {{ cr.hw }}.L height ;;
    B store_tail ;;
{% else %}
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; ADD LR12 LR12 {{ cr.row_step }} ; INC LR6 1 ; BEQ LR6 {{ cr.hw }}.L store_tail ;;
    BLT.S LR14 {{ cr.last_lane }} height ;;
    SET LR11 LR4 ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; B height_chunk ;;
{% endif %}
store_tail:
    SET LR11 LR4 ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR8 1 ; ADD LR3 LR3 {{ cr.step }} ;;
    BLT.S LR8 {{ cr.hw }}.H width ;;
    INC LR7 1 ; ADD LR3 LR3 {{ cr.batch_adjust }} ;;
    BLT.S LR7 {{ cr.cb }}.H batch ;;
    INC LR9 1 ; INC LR1 1 ; INC LR5 1 ;;
    BLT.S LR1 LR15 no_wrap ;;
    SET LR1 CR0 ; SET LR5 LR15 ; INC LR2 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.cb }}.L channel ;;
    HALT ;;
