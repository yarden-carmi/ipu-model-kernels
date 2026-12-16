    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ;;
channel:
{% for g in range((out0_d2 + 8) // 9) %}
    MULT.RC.VE LR15 LR7 0 LR15 {{ cr.all }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if g == (out0_d2 + 8) // 9 - 1 else cr.all }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ;;
{% endfor %}
    INC LR6 1 ; INC LR7 1 ; BLT.S LR6 {{ cr.chm1 }} next ;;
    HALT ;;
next:
    BNE LR7 {{ cr.c128 }} channel ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; SET LR7 CR0 ;;
    BEQ CR0 CR0 channel ;;
