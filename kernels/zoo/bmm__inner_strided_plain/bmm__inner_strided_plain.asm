    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR4 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; DEC LR4 1 ;;
pack_head:
    SET LR5 LR1 ; SET LR6 {{ cr.n }} ;;
pack_row:
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dot }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dot }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR4 ; ADD LR5 LR5 {{ cr.steps }}.H ; INC LR4 1 ; DEC LR6 1 ; BNE LR6 CR1 pack_row ;;
    ADD LR2 LR2 {{ cr.dot }}.H ; DEC LR3 1 ; BEQ LR3 CR1 compute_start ;;
    BLT.S LR2 LR14 pack_head ;;
    DEC LR2 128 ; INC LR1 1 ; B pack_head ;;
compute_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.b }} ;;
    SET LR4 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
compute_head:
    SET LR7 LR1 ; SET LR8 {{ cr.m }} ;;
compute_row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR10 LR4 ; SET LR11 {{ cr.n }} ; SET LR13 CR0 ;;
    DEC LR13 1 ; ADD LR7 LR7 {{ cr.steps }}.L ; BEQ LR8 CR1 single_row ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR14 ; ADD LR12 LR2 LR14 ; SET LR15 {{ cr.n }} ;;
    DEC LR15 1 ; ADD LR7 LR7 {{ cr.steps }}.L ;;
dot_loop:
    LD.MULT R0 LR10 {{ cr.packed }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dot }}.L ; INC LR13 1 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR15 {{ cr.dot }}.L ; INC LR10 1 ; INC LR15 1 ; DEC LR11 1 ; BNE LR11 CR1 dot_loop ;;
    DEC LR8 2 ; B store_last ;;
single_row:
    LD.MULT R0 LR10 {{ cr.packed }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dot }}.L ; INC LR10 1 ; INC LR13 1 ; DEC LR11 1 ; BNE LR11 CR1 single_row ;;
    DEC LR8 1 ;;
store_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    BNE LR8 CR0 compute_row ;;
    ADD LR4 LR4 {{ cr.n }} ; ADD LR2 LR2 {{ cr.dot }}.H ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLT.S LR2 LR14 compute_head ;;
    DEC LR2 128 ; INC LR1 1 ; B compute_head ;;
done:
    HALT ;;
