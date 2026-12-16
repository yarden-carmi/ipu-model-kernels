{# Pass A: S = in0 + in1 row by row, in the inputs' layout (rows (d1, chunk), lanes d2), into scratch. #}
{# Pass B: out0 row k (= d2) lane i (= d1) is S[i, k]: each output row gathers 128 elements, one a word. #}
    SET LR2 CR0 ; SET LR4 LR14 ;;
    INC LR2 128 ;;
passA:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s }} LR4 ; BLT.S LR4 {{ cr.rows_last }} passA ;;
    SET LR2 CR0 ; SET LR3 LR14 ;;
cloop:
    SET LR6 CR0 ;;
lloop:
    SET LR9 LR2 ; SET LR10 LR14 ; SET LR8 CR0 ; LD.MULT R0 LR2 {{ cr.s }} ;;
elem:
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; ADD LR9 LR9 {{ cr.plane }} ; INC LR8 1 ; INC LR10 1 ; LD.MULT R0 LR9 {{ cr.s }} ; BLT.S LR8 {{ cr.lane_last }} elem ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.lane_last }} lloop ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.chunks_last }} cloop ;;
    HALT ;;
