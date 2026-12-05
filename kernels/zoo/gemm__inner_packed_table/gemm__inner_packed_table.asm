{% macro store(ds) %}
{% if act_out0 == 'hardswish' %}
    LD.MULT R0 LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% else %}
    LD.MULT R0 LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_tmp }}.L CR0 LR2 ;;
    LD.MULT R0 LR2 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_tmp }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR6 ;;
    INC LR6 1 ;;
{% endfor %}
batch:
    SET LR13 {{ cr.in0_d2 }} ; SET LR3 CR0 ;;
height:
    SET LR14 {{ cr.in0_d3 }} ;;
width:
    SET LR9 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
tile:
    SET LR4 LR10 ; SET LR6 CR0 ;;
    LD.MULT R0 LR9 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ;;
tap:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.stride }} ; INC LR6 1 ; INC LR5 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} tap ;;
    INC LR7 1 ;;
    BEQ LR7 LR15 last_tile ;;
    {{ store(cr.full) }}
    INC LR11 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
{% if in0_d2 == 1 and in0_d3 == 1 %}
    INC LR11 1 ; INC LR10 1 ;;
    ADD LR10 LR10 LR8 ; DEC LR12 1 ;;
    BNE LR12 CR0 batch ;;
    HALT ;;
{% else %}
    INC LR11 1 ; INC LR3 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 width_next ;;
{% if in0_d3 <= 128 %}
{% set p = [in0_d2, 128 // in0_d3] | min %}
{% if in0_d2 % p != 0 %}{% set p = 1 %}{% endif %}
    SET LR6 CR0 ;;
    INC LR6 {{ p * in0_d3 }} ;;
    BLT.S LR3 LR6 height_done ;;
    SET LR3 CR0 ; INC LR10 1 ;;
height_done:
{% else %}
    SET LR3 CR0 ; INC LR10 1 ;;
{% endif %}
    DEC LR13 1 ;;
    BNE LR13 CR0 height ;;
    ADD LR10 LR10 LR8 ; DEC LR12 1 ;;
    BNE LR12 CR0 batch ;;
    HALT ;;
width_next:
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR3 LR6 width ;;
    SET LR3 CR0 ; INC LR10 1 ; B width ;;
{% endif %}
