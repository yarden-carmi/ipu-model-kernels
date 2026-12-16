{% macro mac() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.lastm }} lane ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR9 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR5 CR0 ; SET LR6 {{ cr.tiles }} ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ;;
tile:
    SET LR4 LR9 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    DEC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
lane:
    {{ mac() }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.y }} LR5 ;;
    INC LR5 1 ; ADD LR9 LR9 {{ cr.s0_k }} ; DEC LR6 1 ;;
    BNE LR6 CR0 tile ;;
    SET LR5 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR6 1 ;;
mul:
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR4 LR5 ;;
    LD.MULT.CYCLIC LR4 {{ cr.y }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 mul ;;
    {# the last tile: its stored tail lanes are padding, which must be 0 #}
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR4 LR5 ;;
    LD.MULT.CYCLIC LR4 {{ cr.y }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
