    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 {{ cr.batches }} ; DEC LR8 1 ;;
batch:
    SET LR10 {{ cr.n }} ; SET LR11 CR0 ;;
channel:
    SET LR12 {{ cr.height }} ; SET LR13 CR0 ;;
height:
    SET LR14 {{ cr.widthrows }} ;;
pixel:
    SET LR1 LR11 ; SET LR5 LR7 ; SET LR6 {{ cr.k }} ;;
    DEC LR1 1 ; SUB LR5 LR5 {{ cr.plane }} ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.coeff }} ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.plane }} ; DEC LR3 1 ;;
{% if k <= 32 %}
{% macro mac_unrolled() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.plane }} ; INC LR3 1 ;;
{% endmacro %}
{% for i in range(k) %}{{ mac_unrolled() }}{% endfor %}
{% else %}
mac:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.plane }} ; INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 mac ;;
{% endif %}
    BEQ LR14 CR1 last_width ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR7 1 ; DEC LR14 1 ; B pixel ;;
last_width:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR7 1 ; DEC LR12 1 ; BNE LR12 CR1 height ;;
    SUB LR7 LR7 {{ cr.plane }} ; INC LR11 3 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    ADD LR7 LR7 {{ cr.batch }} ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
