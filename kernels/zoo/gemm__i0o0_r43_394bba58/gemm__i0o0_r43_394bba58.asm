    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
    DEC LR3 1 ;;
    SET LR10 CR0 ;; 
    INC LR10 128 ; SET LR11 CR1 ;;
    INC LR11 1 ;;
position:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.n }} ;;
    DEC LR4 1 ; DEC LR6 1 ;;
feature:
    {% if bias %}LD.MULT R1 LR5 {{ cr.b }} ;{% endif %} SET LR7 LR3 ; SET LR8 {{ cr.k }} ; SET LR9 LR4 ;;
    {% if bias %}MULT.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% else %}MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endif %} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; INC LR7 1 ; BEQ LR8 CR1 last ;;
dot:
    LD.MULT R0 LR9 {{ cr.w }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; INC LR7 1 ; DEC LR8 1 ; BGT.S LR8 LR11 dot ;;
last:
    LD.MULT R0 LR9 {{ cr.w }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR4 LR4 {{ cr.k }} ; INC LR5 1 ;;
    DEC LR6 1 ; BNE LR6 CR0 feature ;;
    ADD LR3 LR3 {{ cr.k }} ; INC LR1 1 ; BLT.S LR1 {{ cr.posm1 }} position ;;
    HALT ;;
