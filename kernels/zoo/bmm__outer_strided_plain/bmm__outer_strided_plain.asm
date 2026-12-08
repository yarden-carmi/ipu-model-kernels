{# Both inputs put the token dimension on lanes.  This makes each product
   a vector of output rows and avoids transposing either heads view.  The
   reduction streams the next in0 row in the MULT word; in1 needs the
   preceding load word because the machine has one load slot per word. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR10 CR1 ;;
    INC LR10 1 ;;
    DEC LR14 1 ;;
head:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR3 LR14 ;;
row:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR15 LR12 ; ADD LR8 LR1 LR6 ; SET LR9 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    BEQ LR9 CR1 single ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.steps }}.H ; ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR9 1 ;;
    BEQ LR9 CR1 last ;;
reduce:
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.steps }}.H ; ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR9 1 ; BNE LR9 LR10 reduce ;;
last:
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; INC.MODP2 LR5 CR1 7 ;;
    ADD LR3 LR3 {{ cr.outstep }} ;;
    BNE LR5 CR0 next_row ;;
    INC LR12 1 ;;
next_row:
    BLT.S LR4 {{ cr.n }} row ;;
    ADD LR1 LR1 {{ cr.headstep }}.L ; ADD LR15 LR15 {{ cr.headstep }}.H ; ADD LR14 LR14 {{ cr.tiles }} ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    B tile ;;
