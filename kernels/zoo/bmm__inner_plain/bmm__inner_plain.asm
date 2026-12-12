{% if n == 64 and k % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    INC LR14 64 ;;
head64:
    SET LR4 CR0 ;;
row64:
    SET LR6 LR2 ; SET LR10 {{ cr.k }} ; SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
pair64:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; BLT.S LR7 {{ cr.pair_end }} regular64 ;;
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ;;
    DEC LR10 128 ; INC LR1 1 ;;
    BNE LR10 CR0 chunk64 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.m_last }} row64 ;;
    ADD LR2 LR2 {{ cr.bhead_new }} ; INC LR9 1 ; BLT.S LR9 {{ cr.b_last }} head64 ;;
    HALT ;;
regular64:
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; B pair64 ;;
chunk64:
    SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; B pair64 ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR3 CR0 ;;
head:
    SET LR4 CR0 ;;
row:
    SET LR5 CR0 ; SET LR6 LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
tile:
    SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    DEC LR7 1 ; INC LR8 64 ;;
pair:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; INC LR7 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; BLT.S LR7 {{ cr.pair_end }} pair ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR5 1 ; BLT.S LR5 {{ cr.tile_last }} next_tile ;;
    INC LR3 1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.m_last }} row ;;
    ADD LR2 LR2 {{ cr.bhead_new }} ;;
    INC LR9 1 ; BLT.S LR9 {{ cr.b_last }} head ;;
    HALT ;;
next_tile:
    INC LR3 1 ; B tile ;;
{% endif %}
