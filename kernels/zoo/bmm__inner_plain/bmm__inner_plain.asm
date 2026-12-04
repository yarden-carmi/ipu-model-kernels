    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR15 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    SET LR13 CR0 ; SET LR6 {{ cr.b }} ; DEC LR2 2 ;;
    DEC LR13 1 ; DEC LR7 1 ; DEC LR1 2 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 2 ; SET LR3 LR4 ; SET LR5 {{ cr.m }} ; B X2b ;;
head:
    SET LR5 {{ cr.m }} ;;
X2a:
    LD.MULT R0 LR1 {{ cr.in0 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 2 ; SET LR3 LR4 ;;
X2b:
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; SET LR12 LR13 ; INC LR7 1 ;;
c0:
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.widths }}.L ; INC LR12 1 ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; INC LR3 2 ; BLT.S LR12 {{ cr.n_end }} c0 ;;
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.widths }}.L ; INC LR12 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR3 LR4 CR1 ; INC LR2 2 ;;
X3:
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; SET LR12 LR13 ;;
c1:
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.widths }}.H ; INC LR12 1 ; LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; INC LR3 2 ; BLT.S LR12 {{ cr.n_end }} c1 ;;
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.widths }}.H ; INC LR12 1 ; DEC LR5 1 ; BGT.S LR5 CR1 X2a ;;
    ADD LR4 LR4 {{ cr.head_stride }} ; DEC LR6 1 ; BGT.S LR6 CR1 head ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    HALT ;;
