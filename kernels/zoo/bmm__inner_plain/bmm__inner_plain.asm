    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 LR14 ; DEC LR2 1 ;;
batch:
    SET LR5 {{ cr.s0_m }} ;;
row:
    SET LR6 {{ cr.tiles }} ; SET LR7 LR1 ;;
tile:
    SET LR8 LR7 ; SET LR9 CR0 ; SET LR10 {{ cr.s0_k }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR9 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR3 ;;
    MULT.RC.VE LR3 LR9 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ; DEC LR10 1 ; BEQ LR10 CR1 reduce_done ;;
{# Load each subsequent K row before consuming it. #}
reduce:
    ADD LR8 LR8 {{ cr.tiles }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR3 ;;
    MULT.RC.VE LR3 LR9 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; DEC LR10 1 ; BGT.S LR10 CR1 reduce ;;
reduce_done:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.VE LR3 {{ cr.fp_top }} 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 {{ cr.fp_base }} 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR3 {{ cr.nx_scale }} 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; DEC LR6 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR0 1 ; DEC LR5 1 ; BGT.S LR5 CR1 row ;;
    ADD LR1 LR1 {{ cr.bstep }} ; DEC LR4 1 ; BGT.S LR4 CR1 batch ;;
    HALT ;;
