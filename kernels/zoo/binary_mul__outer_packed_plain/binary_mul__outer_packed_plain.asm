    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR14 CR0 ; DEC LR0 1 ; DEC LR1 1 ;;
{% if broadcast == 'col' %}
channel:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; SET LR3 CR0 ;;
row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.plane }} row ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.channels }} channel ;;
{% else %}
    SET LR4 CR1 ;;
row:
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.rows }} row ;;
{% endif %}
    HALT ;;
