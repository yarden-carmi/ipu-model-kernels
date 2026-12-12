    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR7 CR0 ; SET LR8 LR1 ;;
row:
    SET LR9 CR0 ;;
tile:
    SET LR10 LR8 ; SET LR11 LR2 ; ADD LR12 LR3 LR9 ;;
    SET LR13 {{ cr.k }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
{% if k >= 3 and k <= 128 and 128 % k == 0 and in0_d2 % 128 == 0 %}
    DEC LR11 1 ; DEC LR13 2 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; ADD LR12 LR12 {{ cr.tiles }} ; LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
fast_reduce:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; ADD LR12 LR12 {{ cr.tiles }} ; DEC LR13 1 ; LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ; BGT.S LR13 CR1 fast_reduce ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ;;
{% else %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR13 1 ;;
    BEQ LR13 CR0 store ;;
reduce:
    INC.MODP2 LR11 CR1 7 ; ADD LR12 LR12 {{ cr.tiles }} ;;
    BNE LR11 CR0 loaded ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
loaded:
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR13 1 ;;
    BNE LR13 CR0 reduce ;;
{% endif %}
store:
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; B stored ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
stored:
    INC LR4 1 ; BLT.S LR9 {{ cr.tiles }} tile ;;
    INC LR7 1 ; ADD LR2 LR2 {{ cr.k }} ;;
row_normalize:
    BLT.S LR2 LR14 row_normalized ;;
    DEC LR2 128 ; INC LR8 1 ; B row_normalize ;;
row_normalized:
    BLT.S LR7 {{ cr.m }} row ;;
    SET LR1 LR8 ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR3 LR3 {{ cr.bstride }} ; INC LR6 1 ;;
normalize:
    BLT.S LR2 LR14 normalized ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR6 {{ cr.heads }} head ;;
    SET LR6 CR0 ; SET LR2 CR0 ; ADD LR1 LR1 LR15 ; B head ;;
done:
    HALT ;;
