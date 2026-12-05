{% macro coef() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.start_row }} ; SET LR3 {{ cr.m }} ;;
    SET LR7 {{ cr.start_lane }} ; SET LR2 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ;;
    INC LR9 128 ;;
row:
    SET LR4 CR0 ; SET LR5 {{ cr.ochunks }} ;;
    DEC LR4 1 ;;
tile:
    {{ coef() }} ; SET LR6 LR1 ; SET LR8 {{ cr.k }} ;;
    SUB LR6 LR6 {{ cr.ichunks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ coef() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ;;
{% if k > 1 %}
    DEC LR8 1 ;;
reduce:
    LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.ichunks }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ; DEC LR8 1 ; BLT.S CR1 LR8 reduce ;;
{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.ichunks }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ LR5 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; DEC LR3 1 ;;
    BEQ LR3 CR0 done ;;
    BLT.S LR7 LR9 row ;;
    SET LR7 CR0 ; INC LR1 1 ; B row ;;
done:
    HALT ;;
