{% macro row(first, next) %}
    MULT.RC.VE LR4 CR1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if first else '' }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX {% if next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR1 ; SET LR6 CR0 ;;
    DEC LR4 1 ; DEC LR1 1 ; DEC LR6 1 ;;
channel:
    SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ row(true, true) }}
    {{ row(false, false) }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.pooled }} LR6 ; INC LR6 1 ; DEC LR1 1 ; INC LR3 1 ;;
pool_y:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ row(true, true) }}
    {{ row(false, true) }}
    {{ row(false, false) }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.pooled }} LR6 ; INC LR6 1 ; DEC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d2 }} pool_y ;;
    INC LR2 1 ; INC LR1 1 ;;
    BLT.S LR2 {{ cr.planes }} channel ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
batch:
    SET LR3 CR0 ;;
out_y:
    SET LR9 CR0 ; SET LR4 CR0 ;;
out_x:
    ADD LR8 LR1 LR3 ; SET LR10 CR0 ;;
    LD.MULT R0 LR8 {{ cr.pooled }} ; DEC LR10 1 ;;
    BEQ {{ cr.last_channel }} CR0 last ;;
gather:
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR10 {{ cr.one }}.L ; LD.MULT R0 LR8 {{ cr.pooled }} ; ADD LR8 LR8 {{ cr.out0_d2 }} ; INC LR10 1 ; BLT.S LR10 LR15 gather ;;
last:
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR10 {{ cr.one }}.L ; INC LR10 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR9 2 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} out_x ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d2 }} out_y ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d0 }} batch ;;
    HALT ;;
