{# Stream one uncompressed RHS column per dot product. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 {{ cr.b }} ;;
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    SET LR11 LR10 ;;
    DEC LR11 1 ;;
head:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR3 {{ cr.n }} ; SET LR4 CR0 ;;
column:
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.dot }}.L ; INC LR6 1 ; DEC LR3 1 ; BEQ LR4 LR11 full ;;
    INC LR4 1 ; BNE LR3 CR0 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; B next_head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR4 CR0 ;;
    INC LR7 1 ; BNE LR3 CR0 column ;;
    B head_advance ;;
next_head:
    INC LR7 1 ;;
head_advance:
    DEC LR8 1 ; BEQ LR8 CR1 done ;;
    BEQ LR9 CR0 first_half ;;
    INC LR5 1 ; SET LR9 CR0 ; B head ;;
first_half:
    INC LR9 64 ; B head ;;
done:
    HALT ;;
