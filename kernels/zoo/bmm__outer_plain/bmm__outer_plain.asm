    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR14 128 ;;
group:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
row:
    SET LR7 CR0 ; ADD LR12 LR1 LR6 ; SET LR13 LR2 ;;
    SET LR11 CR0 ;;
head:
    SET LR8 LR12 ; SET LR9 LR13 ; SET LR10 {{ cr.k }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    BEQ LR10 CR1 only_one ;;
    MULT.RC.VE LR11 LR5 0 LR15 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.steps }}.L ; ADD LR9 LR9 {{ cr.steps }}.H ; DEC LR10 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
inner:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ; BEQ LR10 CR1 last ;;
    MULT.RC.VE LR11 LR5 0 LR15 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.steps }}.L ; ADD LR9 LR9 {{ cr.steps }}.H ; DEC LR10 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; B inner ;;
last:
    MULT.RC.VE LR11 LR5 0 LR15 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B finish ;;
only_one:
    MULT.RC.VE LR11 LR5 0 LR15 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR7 1 ;;
    INC LR3 1 ; BEQ LR7 {{ cr.groupheads }}.H next_row ;;
    ADD LR12 LR12 {{ cr.ahead }} ; ADD LR11 LR11 {{ cr.n }} ;;
    BLT.S LR11 LR14 head ;;
    DEC LR11 128 ; INC LR13 1 ; B head ;;
next_row:
    INC LR4 1 ; INC LR5 1 ;;
    BEQ LR4 {{ cr.m }} next_group ;;
    BLT.S LR5 LR14 row ;;
    SET LR5 CR0 ; INC LR6 1 ; B row ;;
next_group:
    INC LR0 1 ; ADD LR2 LR2 {{ cr.bgroup }} ;;
    BEQ LR0 {{ cr.groupheads }}.L done ;;
    {% for i in range(1) %}SET LR7 {{ cr.groupheads }}.H ;{% endfor %}
    B advance_group ;;
advance_group:
    ADD LR1 LR1 {{ cr.ahead }} ; DEC LR7 1 ; BGT.S LR7 CR1 advance_group ;;
    B group ;;
done:
    HALT ;;
