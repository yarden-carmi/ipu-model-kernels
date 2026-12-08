    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR15 LR8 ;;
batch:
    SET LR2 LR14 ; SET LR12 {{ cr.in0_d1 }} ;;
pixel:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR5 1 ;;
tile:
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SET LR4 LR2 ; SET LR6 {{ cr.k }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR1 CR0 ;;
tap:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR6 1 ;;
    INC LR1 1 ;;
    BEQ LR6 CR0 end_tap ;;
    BNE LR1 LR9 tap ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR1 CR0 ; B tap ;;
end_tap:
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; DEC LR7 1 ;;
    BEQ LR7 CR0 last_tile ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    ADD LR2 LR2 {{ cr.batch_step }} ; DEC LR12 1 ;;
    BNE LR12 CR0 pixel ;;
    ADD LR14 LR14 {{ cr.pitch }} ; DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
