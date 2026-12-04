    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.height }} ; DEC LR2 1 ;;
row:
    SET LR7 CR0 ; SET LR9 {{ cr.width }} ;;
pixel:
    SET LR4 CR0 ; SET LR5 {{ cr.ochunks }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 LR1 ; SET LR8 {{ cr.k }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not loop.last %}; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.height }}{% endif %} ;;
{% endfor %}
{% else %}
reduce:
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR6 LR6 {{ cr.height }} ; DEC LR8 1 ;;
    BEQ LR8 CR0 finish ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; B reduce ;;
finish:
{% endif %}
    BEQ LR5 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR5 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 pixel ;;
    INC LR1 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 row ;;
    HALT ;;
