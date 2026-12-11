    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
pack_head:
    SET LR6 LR1 ; SET LR7 LR14 ;;
pack_row:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR4 ;;
{% if in1_d2 == 64 %}
    INC LR4 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 pack_row_done ;;
    INC LR3 64 ;;
    BLT.S LR3 LR15 pack_row ;;
    DEC LR3 128 ; INC LR6 1 ; B pack_row ;;
pack_row_done:
    SET LR3 CR0 ;;
{% else %}
    INC LR4 1 ; ADD LR6 LR6 {{ cr.agap }} ; DEC LR7 1 ; BNE LR7 CR1 pack_row ;;
{% endif %}
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} pack_done ;;
    ADD LR3 LR3 {{ cr.k }} ;;
    BLT.S LR3 LR15 pack_head ;;
    DEC LR3 128 ; INC LR1 1 ; B pack_head ;;
pack_done:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR11 CR0 ; SET LR13 CR1 ;;
    INC LR13 1 ;;
head:
    SET LR5 CR0 ; SET LR6 LR1 ;;
row:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR7 LR2 ; SET LR8 CR0 ; SET LR12 LR14 ;;
tile:
    SET LR9 CR0 ; SET LR10 LR12 ;;
    BLT.S LR10 LR15 ready ;;
    SET LR10 LR15 ;;
ready:
    DEC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.packed }} ; DEC LR9 1 ; INC LR7 1 ; BEQ LR10 CR1 last_dot ;;
dot:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dotds }}.L ; LD.MULT R0 LR7 {{ cr.packed }} ; INC LR9 1 ; INC LR7 1 ; DEC LR10 1 ; BNE LR10 LR13 dot ;;
last_dot:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dotds }}.L ; INC LR9 1 ; INC LR7 1 ;;
store:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR6 LR6 {{ cr.arows }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    INC LR11 1 ; ADD LR2 LR2 LR14 ;;
    BEQ LR11 {{ cr.b }} done ;;
    ADD LR3 LR3 {{ cr.k }} ;;
    BLT.S LR3 LR15 head ;;
    DEC LR3 128 ; INC LR1 1 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; DEC LR12 128 ; B tile ;;
done:
    HALT ;;
