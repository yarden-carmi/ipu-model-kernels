{% macro tile() %}
    SET LR4 LR10 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    LD.MULT R0 LR9 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
tap:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.widthblocks }} ; INC LR6 1 ; INC LR5 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} tap ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    SET LR12 {{ cr.in0_d0 }} ;;
batch:
    SET LR13 {{ cr.in0_d2 }} ;;
height:
    SET LR14 {{ cr.in0_d3 }} ; SET LR3 CR0 ;;
width:
    SET LR9 CR0 ; SET LR7 CR0 ;;
    {{ tile() }}
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; INC LR3 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 width_next ;;
    SET LR10 LR4 ; DEC LR13 1 ;;
{% if in0_d3 > 128 %}
    DEC LR10 {{ (in0_d3 - 1) // 128 }} ;;
{% endif %}
    BNE LR13 CR0 height ;;
    DEC LR12 1 ;;
    BNE LR12 CR0 batch ;;
    HALT ;;
width_next:
    INC LR7 128 ;;
    BLT.S LR3 LR7 width ;;
    SET LR3 CR0 ; INC LR10 1 ; B width ;;
