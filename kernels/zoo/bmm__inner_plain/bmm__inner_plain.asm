    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR1 {{ cr.chunks }} ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    BEQ LR1 CR1 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.widths }}.L ; INC LR2 1 ; DEC LR1 1 ;;
loop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; BEQ LR1 CR1 tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.widths }}.L ; INC LR2 1 ; DEC LR1 1 ; B loop ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.widths }}.H ; B store ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.widths }}.H ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    HALT ;;
