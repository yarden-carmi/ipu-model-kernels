{% macro horizontal(tag, first=false) %}
    MULT.EE LR8 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L ;;
    MULT.EE LR6 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ;;
    MULT.EE LR7 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
row:
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR1 ;;
pixel:
    SET LR9 CR0 ; SET LR3 LR0 ;;
channel:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ horizontal('center', true) }}
    BEQ LR2 CR0 no_top ;;
    SET LR5 LR3 ;;
    DEC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ horizontal('top') }}
no_top:
    BGE.S LR2 {{ cr.lasty }} no_bottom ;;
    SET LR5 LR3 ;;
    INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ horizontal('bottom') }}
no_bottom:
    ADD LR3 LR3 {{ cr.width }} ; INC LR9 1 ; BLT.S LR9 {{ cr.count }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR4 1 ; INC LR6 2 ; INC LR7 2 ;;
    SET LR8 LR6 ;;
    DEC LR8 1 ;;
    INC LR1 1 ;;
    BLT.S LR4 {{ cr.ow }} pixel ;;
    INC LR0 2 ; INC LR2 2 ;;
    BLT.S LR2 {{ cr.lasty }} row ;;
    HALT ;;
