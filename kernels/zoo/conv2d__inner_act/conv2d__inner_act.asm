{% set qi = cr.qf_in0 ~ '.L' %}
{% macro row(k) %}
    SET LR9 LR2 ;;
    {% if k %}INC LR9 {{ k }} ;;{% endif %}
    BLT.S LR9 CR0 skip_{{k}} ;;
    BGE.S LR9 {{ cr.height }} skip_{{k}} ;;
    SET LR6 LR9 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
channel_{{k}}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD ; INC LR7 1 ; ADD LR6 LR6 {{ cr.height }} ; INC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ; BLT.S LR8 LR14 channel_{{k}} ;;
    B next_{{k}} ;;
skip_{{k}}:
    INC LR7 192 ;;
next_{{k}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR10 {{ cr.width }} ;;
    DEC LR10 1 ; SET LR11 {{ cr.height }} ; SET LR14 CR0 ;;
    DEC LR11 1 ; INC LR14 63 ;;
    DEC LR11 1 ;;
    SET LR15 {{ cr.zero }} ; LD.MULT R1 LR15 {{ cr.weights }} ;;
y_loop:
    SET LR3 CR0 ;;
x_loop:
    SET LR4 LR3 ; SET LR5 LR3 ; SET LR7 CR0 ;;
    DEC LR4 1 ; INC LR5 1 ;;
    BNE LR3 CR0 left_ok ;;
    SET LR4 CR0 ;;
    INC LR4 255 ;;
left_ok:
    BNE LR3 LR10 right_ok ;;
    SET LR5 CR0 ;;
    INC LR5 255 ;;
right_ok:
    LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
    {{ row(0) }}
    {{ row(1) }}
    {{ row(2) }}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 LR10 x_loop ;;
    INC LR2 1 ; BLT.S LR2 LR11 y_loop ;;
    HALT ;;
