    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR2 1 ; INC LR4 128 ; SET LR8 {{ cr.n }} ;;
    DEC LR8 2 ;;
row:
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
    DEC LR6 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
column:
    {% if n == 1 %}B last ;;{% endif %}
    MULT.RC.VV LR1 R0 0 LR5 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.dotds }}.L ; INC LR6 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; BLT.S LR6 LR8 column ;;
last:
    MULT.RC.VV LR1 R0 0 LR5 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.dotds }}.L ; INC LR6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    ADD LR1 LR1 {{ cr.k }} ;;
    BLT.S LR1 LR4 next_row ;;
    INC LR0 1 ; SET LR1 CR0 ;;
next_row:
    BLT.S LR3 {{ cr.m }} row ;;
    HALT ;;
